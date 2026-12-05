require "exifr/jpeg"

# アップロード処理:
# - folder_path 未指定なら EXIF 撮影日から /yyyy年/mm月/dd日 に自動振り分け (ADR-014)
# - 新規に実体化されたパスへ first-creator オーナーを記録 (ADR-019)。
#   guest アップロードは最も近い既存祖先のオーナーに帰属
class PhotoUploader
  Result = Struct.new(:photos, :folders, keyword_init: true)

  # 受理する形式 (実バイトの magic sniffing で判定。宣言 content_type は信用しない)。
  # HEIC は Safari が Web アップロード時に JPEG へ自動変換するため実需がなく、
  # 生 HEIC (ファイルアプリ経由等) はサムネ生成が libvips のビルド依存になるので拒否
  ALLOWED_TYPES = %w[image/jpeg image/png image/webp image/gif].freeze
  HEIC_TYPES = %w[image/heic image/heif image/heic-sequence image/heif-sequence].freeze

  def self.upload!(files:, uploader:, folder_path: nil, tag_names: [], owner_for_new_paths: nil)
    files = Array(files)
    raise ArgumentError, "no files" if files.empty?

    typed = files.map { |file| [ file, validate_file!(file) ] }
    tags = Array(tag_names).map(&:strip).reject(&:empty?).uniq
                           .map { |name| Tag.find_or_create_by!(name: name) }

    photos = ActiveRecord::Base.transaction do
      typed.map do |file, content_type|
        shot_at = infer_shot_time(file)
        dest = folder_path.presence&.then { |p| normalize(p) } || auto_folder_path(shot_at)
        register_first_creator!(dest, owner_for_new_paths || uploader)

        photo = Photo.create!(
          user: uploader,
          folder_path: dest,
          file_name: sanitize_name(file.original_filename),
          title: file.original_filename.to_s.presence || "photo",
          taken_at: shot_at,
          exif: nil
        )
        photo.image.attach(io: file.to_io, filename: photo.file_name,
                           content_type: content_type)
        tags.each { |t| photo.taggings.create!(tag: t) }
        photo
      end
    end

    Result.new(photos: photos, folders: photos.map(&:folder_path).uniq)
  end

  def self.max_file_size
    ENV.fetch("MAX_UPLOAD_MB", "50").to_i.megabytes
  end

  # 実バイトの sniffing で形式とサイズを検証し、実体の content_type を返す。
  # ArgumentError はコントローラ側で 422 + メッセージとしてそのまま返る
  def self.validate_file!(file)
    type = Marcel::MimeType.for(file.tempfile.tap(&:rewind))
    file.tempfile.rewind
    name = file.original_filename.to_s.presence || "ファイル"

    if HEIC_TYPES.include?(type)
      raise ArgumentError,
            "#{name}: HEIC/HEIF は未対応です。写真アプリから選択すると自動で JPEG に変換されます"
    end
    unless ALLOWED_TYPES.include?(type)
      raise ArgumentError, "#{name}: 対応形式は JPEG / PNG / WebP / GIF です"
    end
    if file.size > max_file_size
      raise ArgumentError, "#{name}: サイズ上限 #{max_file_size / 1.megabyte}MB を超えています"
    end

    type
  end

  def self.infer_shot_time(file)
    if file.content_type.to_s.include?("jpeg") || file.original_filename.to_s.downcase.end_with?(".jpg", ".jpeg")
      exif = EXIFR::JPEG.new(file.tempfile.tap(&:rewind))
      time = exif.date_time_original || exif.date_time
      file.tempfile.rewind
      return time if time
    end
    Time.current
  rescue EXIFR::MalformedJPEG, StandardError
    file.tempfile.rewind
    Time.current
  end

  def self.auto_folder_path(time)
    # 旧システム由来の「/2015年/10月」などと同じく単位付き。月日はゼロ埋めして名前順＝日付順にする
    time.strftime("/%Y年/%m月/%d日")
  end

  # dest とその祖先のうち「まだ写真が存在しないパス」にオーナーを記録する。
  # 既存パス（歴史的に実体化済み）は主張しない
  def self.register_first_creator!(dest, owner)
    AccessPolicy.ancestor_chain(dest).each do |seg|
      next if seg == "/"
      next if FolderOwner.exists?(folder_path: seg)
      next if path_materialized?(seg)

      FolderOwner.create!(folder_path: seg, user: owner)
    end
  end

  def self.path_materialized?(path)
    prefix = path.gsub(/[\\%_]/) { |c| "\\#{c}" } + "/"
    Photo.where("folder_path = ? OR folder_path LIKE ?", path, "#{prefix}%").exists?
  end

  def self.normalize(path)
    segments = path.to_s.split("/").map(&:strip).reject(&:empty?)
    raise ArgumentError, "invalid path" if segments.any? { |s| s == ".." }

    "/" + segments.join("/")
  end

  def self.sanitize_name(name)
    base = File.basename(name.to_s)
    base.presence || "photo_#{SecureRandom.hex(4)}.jpg"
  end
end
