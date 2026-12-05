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
end
