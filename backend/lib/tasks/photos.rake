namespace :photos do
  # 2026-12 まで PhotoUploader が EXIF を保存していなかった分の埋め直し (一回限り)。
  # 原本は EXIF ごと保存されているので、そこから読み直す。旧システムから移した写真は対象外
  # (作成日時が切替日より前。EXIF は旧 DB の値を ETL で移行済み)
  desc "EXIF が空の写真に、保存済みの原本から EXIF を読み直して埋める (SINCE=YYYY-MM-DD 以降の作成分。既定は本番切替日)"
  task backfill_exif: :environment do
    since = Time.zone.parse(ENV.fetch("SINCE", "2026-12-05"))
    scope = Photo.where(exif: nil).where(created_at: since..)
    total = scope.count
    filled = 0

    scope.find_each do |photo|
      next unless photo.image.attached? && photo.image.content_type == "image/jpeg"

      exif, taken_at = photo.image.open { |file| ExifSummary.read(file) }
      next unless exif

      # 撮影日時も、当時は本番の UTC で解釈されて 9 時間ずれていたので読み直した値に直す (フォルダは日付だけなので影響なし)
      photo.update_columns({ exif: exif, taken_at: taken_at }.compact)
      filled += 1
    end

    puts "#{since.to_date} 以降で EXIF が空の写真 #{total} 件のうち #{filled} 件を埋めました"
  end

  # 旧システムは 2022-03 に UTC のコンテナへ移ってから、EXIF の撮影日時 (タイムゾーン無し) を UTC と
  # 解釈して保存しており、その間の写真は taken_at が 9 時間未来にずれたまま ETL で移ってきた
  # (全件突合で 1,310 枚。それ以外の食い違いは無し)。原本の EXIF を日本時間で読んだ値と比べ、
  # ちょうど 9 時間ずれているものだけを直す。既定は件数の表示だけ、APPLY=1 で書き込む (一回限り)
  desc "旧システム由来の 9 時間ずれた撮影日時を原本の EXIF から直す (既定はお試し。APPLY=1 で書き込み)"
  task fix_shifted_taken_at: :environment do
    apply = ENV["APPLY"] == "1"
    before = Time.zone.parse(ENV.fetch("BEFORE", "2026-12-05"))
    service = ActiveStorage::Blob.service
    counts = Hash.new(0)

    Photo.where(created_at: ...before).includes(image_attachment: :blob).find_each do |photo|
      blob = photo.image.attachment&.blob
      next counts[:no_image] += 1 unless blob&.content_type == "image/jpeg"

      # 原本は数 MB あるので image.open (一時ファイルへ丸ごとコピー) は使わず、Disk 上の実体を直接開いて
      # EXIF のヘッダだけ読む (ストレージは全環境 Disk = ADR-025)
      _, exif_time = File.open(service.path_for(blob.key), "rb") { |file| ExifSummary.read(file) }
      next counts[:no_exif] += 1 unless exif_time

      if photo.taken_at == exif_time
        counts[:correct] += 1
      elsif photo.taken_at == exif_time + 9.hours
        counts[:shifted] += 1
        photo.update_columns(taken_at: exif_time) if apply
      else
        counts[:other] += 1
      end
    end

    puts "#{before.to_date} より前の写真: 正しい #{counts[:correct]} / 9 時間ずれ #{counts[:shifted]} / " \
         "それ以外のずれ #{counts[:other]} (触らない) / EXIF なし #{counts[:no_exif]} / JPEG 以外・原本なし #{counts[:no_image]}"
    puts apply ? "9 時間ずれの #{counts[:shifted]} 件を直しました" : "お試し実行です。直すには APPLY=1 を付けて実行してください"
  end
end
