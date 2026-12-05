require "exifr/jpeg"

# JPEG の EXIF から「写真の情報」に出す項目を取り出す (PhotoUploader と photos:backfill_exif が使う)。
# 書式は旧システムから移した写真 (ETL の build_exif) と揃える: shutter "1/120"、aperture "1.8"、focalLength "6.8mm"
module ExifSummary
  # EXIF の日時はタイムゾーンを持たず、EXIFR は実行環境の TZ で解釈する (本番コンテナは UTC なので
  # そのままだと 9 時間ずれる)。利用者は日本にいるので日本時間として読む
  ZONE = ActiveSupport::TimeZone["Asia/Tokyo"]

  module_function

  # io の EXIF を読み [表示用ハッシュ or nil, 撮影日時 or nil] を返す。EXIF が無い・壊れているときは [nil, nil]
  def read(io)
    exif = EXIFR::JPEG.new(io)
    [ summarize(exif), local_time(exif.date_time_original || exif.date_time) ]
  rescue StandardError
    [ nil, nil ]
  ensure
    io.rewind
  end

  def summarize(exif)
    {
      camera: exif.model.to_s.strip.presence,
      lens: exif.lens_model.to_s.strip.presence,
      shutter: exif.exposure_time&.then { |t| shutter(t.to_r) },
      aperture: exif.f_number&.then { |f| decimal(f) },
      focalLength: exif.focal_length&.then { |f| "#{decimal(f)}mm" },
      iso: Array(exif.iso_speed_ratings).first
    }.compact.presence
  end

  def local_time(time)
    time && ZONE.local(time.year, time.month, time.day, time.hour, time.min, time.sec)
  end

  # 1 秒未満は 1/n 表記 (カメラの表示と同じ)、それ以上は秒数
  def shutter(seconds)
    return nil unless seconds.positive?

    seconds < 1 ? "1/#{(1 / seconds).round}" : decimal(seconds)
  end

  def decimal(value)
    format("%g", value.to_f.round(1))
  end
end
