require "rails_helper"

RSpec.describe "GET /api/v1/storage (ストレージ使用量)" do
  let!(:user) { User.create!(name: "A", nickname: "a", role: "user", status: "approved") }
  let(:used) { ActiveStorage::Blob.sum(:byte_size) }

  before do
    photo = Photo.create!(user: user, folder_path: "/x", file_name: "1.jpg", title: "1", taken_at: Time.current)
    photo.image.attach(io: StringIO.new("x" * 1234), filename: "1.jpg", content_type: "image/jpeg")
    login_as(user)
  end

  it "上限未設定なら 分母 = 使用量 + ディスクの実際の空き (固定値ではない)" do
    allow(StorageCapacity).to receive(:available_bytes).and_return(100.gigabytes)

    get "/api/v1/storage"
    expect(response.parsed_body).to eq("used_bytes" => used, "total_bytes" => used + 100.gigabytes)
  end

  it "STORAGE_QUOTA_BYTES を設定すればそれが上限 (ディスクの空きは見ない)" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("STORAGE_QUOTA_BYTES").and_return("300000000000")
    expect(StorageCapacity).not_to receive(:available_bytes)

    get "/api/v1/storage"
    expect(response.parsed_body["total_bytes"]).to eq(300_000_000_000)
  end

  it "空き容量を取得できないときは 分母 = 使用量 (落ちずに返す)" do
    allow(StorageCapacity).to receive(:available_bytes).and_return(nil)

    get "/api/v1/storage"
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body["total_bytes"]).to eq(used)
  end

  it "StorageCapacity は実際の df の出力から空き容量 (バイト) を読める" do
    expect(StorageCapacity.available_bytes).to be_a(Integer).and be_positive
  end
end
