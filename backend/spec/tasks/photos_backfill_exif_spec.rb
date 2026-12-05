require "rails_helper"
require "rake"

RSpec.describe "photos:backfill_exif" do
  include ProductionTimezone

  before { Rails.application.load_tasks unless Rake::Task.task_defined?("photos:backfill_exif") }

  let!(:user) { User.create!(name: "A", nickname: "a", role: "user", status: "approved") }

  def photo_with_original(created_at:, exif: nil)
    Photo.create!(user: user, folder_path: "/x", file_name: "p.jpg", title: "p", exif: exif, taken_at: created_at,
                  created_at: created_at).tap do |photo|
      photo.image.attach(io: File.open(Rails.root.join("spec/fixtures/files/exif_iphone.jpg")),
                         filename: "p.jpg", content_type: "image/jpeg")
    end
  end

  def run_task
    expect { Rake::Task["photos:backfill_exif"].execute }.to output.to_stdout
  end

  it "切替日以降にアップロードされ EXIF が空の写真は、原本から EXIF を埋め、9 時間ずれた撮影日時も直す" do
    photo = photo_with_original(created_at: Time.zone.local(2026, 12, 5, 22))
    photo.update_columns(taken_at: Time.utc(2026, 8, 11, 9, 30)) # 修正前は EXIF の 09:30 を UTC として保存していた
    run_task
    expect(photo.reload.exif).to include("camera" => "iPhone 15 Pro", "shutter" => "1/120")
    expect(photo.taken_at).to eq(Time.utc(2026, 8, 11, 0, 30)) # = 09:30 JST
  end

  it "旧システムから移した写真 (切替日より前の作成) と、EXIF が入っている写真には触れない" do
    legacy = photo_with_original(created_at: Time.zone.local(2015, 10, 1))
    filled = photo_with_original(created_at: Time.zone.local(2026, 12, 5, 22), exif: { "camera" => "X" })
    run_task
    expect(legacy.reload.exif).to be_nil
    expect(filled.reload.exif).to eq("camera" => "X")
  end
end
