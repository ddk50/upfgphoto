module AuthHelpers
  def login_as(user)
    allow_any_instance_of(ApplicationController)
      .to receive(:current_user).and_return(user)
  end

  # iPhone 相当の EXIF 付き JPEG (8x8)。撮影日時 2026-08-11 09:30、1/120 秒、f/1.78、6.765mm、ISO 100
  def exif_jpg
    Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/exif_iphone.jpg"), "image/jpeg", true)
  end

  # EXIF なしの偽 JPEG (PhotoUploader は EXIF 不読時に現在時刻へフォールバックする)
  def fake_jpg(name = "test.jpg")
    file = Tempfile.new([ "fake", ".jpg" ])
    file.binmode
    file.write("\xFF\xD8\xFF\xE0fakejpegdata".b)
    file.rewind
    Rack::Test::UploadedFile.new(file.path, "image/jpeg", true).tap do |u|
      u.instance_variable_set(:@original_filename, name)
    end
  end
end

RSpec.configure do |config|
  config.include AuthHelpers, type: :request
end

# 本番コンテナと同じ TZ=UTC でプロセスを動かす (開発機は JST なので、時差のバグがローカルで再現しない)。
# Ruby は ENV["TZ"] の代入でローカルタイムゾーンを切り替える
module ProductionTimezone
  def self.included(base)
    base.around do |example|
      original = ENV["TZ"]
      ENV["TZ"] = "UTC"
      example.run
    ensure
      ENV["TZ"] = original
    end
  end
end
