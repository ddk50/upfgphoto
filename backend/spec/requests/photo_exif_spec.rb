require "rails_helper"

# EXIF の保持を API の入口から出口まで固定する。2026-12 まで PhotoUploader が EXIF を保存しておらず、
# 「写真の情報」にカメラ等が出ない状態で本番稼働していた (photos:backfill_exif で埋め直し)。
# 一度消えると原本からしか復元できないので、アップロード → 詳細 API → 原本配信の各段で確かめる
RSpec.describe "写真の EXIF (アップロードから表示まで)" do
  include ProductionTimezone

  let!(:a) { User.create!(name: "A", nickname: "a", role: "user", status: "approved") }

  # spec/fixtures/files/exif_iphone.jpg の中身を、画面に出す書式に直したもの。
  # 書式は旧システムから移した写真 (ETL) と同じ: 1 秒未満は 1/n、小数は 1 桁に丸める
  let(:iphone_exif) do
    {
      "camera" => "iPhone 15 Pro",
      "lens" => "iPhone 15 Pro back triple camera 6.765mm f/1.78",
      "shutter" => "1/120",
      "aperture" => "1.8",
      "focalLength" => "6.8mm",
      "iso" => 100
    }
  end

  def upload_as_user(file)
    login_as(a)
    post "/api/v1/photos", params: { files: [ file ] }
    expect(response).to have_http_status(:created)
    response.parsed_body["photos"].first["id"]
  end

  it "アップロードした JPEG の EXIF が、写真の詳細 API (「写真の情報」の取得元) で返る" do
    id = upload_as_user(exif_jpg)

    get "/api/v1/photos/#{id}"

    expect(response).to have_http_status(:ok)
    body = response.parsed_body
    expect(body["exif"]).to eq(iphone_exif)
    # EXIF の日時 (タイムゾーン無し) は日本時間として扱う。UTC と取り違えると 9 時間ずれる
    expect(Time.zone.parse(body["taken_at"])).to eq(Time.utc(2026, 8, 11, 0, 30))
    expect(body["folder_path"]).to eq("/2026年/08月/11日")
  end

  it "原本 (variant=original) は EXIF を残したまま配信される (サーバで再エンコードしない)" do
    id = upload_as_user(exif_jpg)

    get "/api/v1/photos/#{id}/image", params: { variant: "original" }

    expect(response).to have_http_status(:ok)
    exif = EXIFR::JPEG.new(StringIO.new(response.body))
    expect(exif.model).to eq("iPhone 15 Pro")
    expect(exif.date_time_original.strftime("%F %R")).to eq("2026-08-11 09:30")
  end

  it "ゲストアップロード (共有リンク経由) でも EXIF が保存され、詳細 API で返る (ADR-010)" do
    link = ShareLink.create!(token: ShareLink.generate_token, folder_path: "/共有ルート",
                             issued_by: a, issued_at: Time.current)
    FolderOwner.create!(folder_path: "/共有ルート", user: a)
    AccessRule.create!(folder_path: "/共有ルート", mode: "guest")

    post "/api/v1/g/#{link.token}/photos", params: { files: [ exif_jpg ] }
    expect(response).to have_http_status(:created)

    login_as(a)
    get "/api/v1/photos/#{Photo.order(:id).last.id}"
    expect(response.parsed_body["exif"]).to eq(iphone_exif)
  end

  it "EXIF の無い画像は exif が null になり、アップロード自体は成功する" do
    id = upload_as_user(fake_jpg)

    get "/api/v1/photos/#{id}"

    expect(response.parsed_body["exif"]).to be_nil
  end
end
