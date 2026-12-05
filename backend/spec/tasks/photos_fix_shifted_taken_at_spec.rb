require "rails_helper"
require "rake"

RSpec.describe "photos:fix_shifted_taken_at", type: :request do
  include ProductionTimezone

  before { Rails.application.load_tasks unless Rake::Task.task_defined?("photos:fix_shifted_taken_at") }
  after { ENV.delete("APPLY") }

  let!(:user) { User.create!(name: "A", nickname: "a", role: "user", status: "approved") }

  # 原本 (spec/fixtures/files/exif_iphone.jpg) の EXIF 撮影日時は 2026-08-11 09:30 (日本時間) = 00:30 UTC
  let(:correct) { Time.utc(2026, 8, 11, 0, 30) }

  def legacy_photo(taken_at)
    Photo.create!(user: user, folder_path: "/2023年", file_name: "p.jpg", title: "p",
                  taken_at: taken_at, created_at: Time.utc(2023, 6, 1)).tap do |photo|
      photo.image.attach(io: File.open(Rails.root.join("spec/fixtures/files/exif_iphone.jpg")),
                         filename: "p.jpg", content_type: "image/jpeg")
    end
  end

  def run_task(apply: false)
    ENV["APPLY"] = "1" if apply
    expect { Rake::Task["photos:fix_shifted_taken_at"].execute }.to output.to_stdout
  end

  it "原本の EXIF よりちょうど 9 時間未来にずれた撮影日時を、日本時間で読んだ正しい値に直す" do
    shifted = legacy_photo(correct + 9.hours) # 旧システムが EXIF の 09:30 を UTC として保存した値
    run_task(apply: true)
    expect(shifted.reload.taken_at).to eq(correct)

    # 「写真の情報」の取得元 API でも正しい日時 (日本時間 2026-08-11 09:30) が返る
    login_as(user)
    get "/api/v1/photos/#{shifted.id}"
    expect(Time.zone.parse(response.parsed_body["taken_at"])).to eq(correct)
  end

  it "正しい写真と、9 時間以外のずれ (原因不明) の写真には触れない" do
    ok = legacy_photo(correct)
    unknown = legacy_photo(correct + 3.hours)
    run_task(apply: true)
    expect(ok.reload.taken_at).to eq(correct)
    expect(unknown.reload.taken_at).to eq(correct + 3.hours)
  end

  it "APPLY=1 が無ければ件数を表示するだけで書き込まない" do
    shifted = legacy_photo(correct + 9.hours)
    expect { Rake::Task["photos:fix_shifted_taken_at"].execute }.to output(/9 時間ずれ 1 .*お試し実行/m).to_stdout
    expect(shifted.reload.taken_at).to eq(correct + 9.hours)
  end
end
