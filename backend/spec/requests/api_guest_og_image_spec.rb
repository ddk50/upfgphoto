require "rails_helper"

RSpec.describe "GET /api/v1/g/:token/og_image (共有リンクの OGP 合成画像, ADR-008/009)" do
  let!(:a) { User.create!(name: "A", nickname: "a", role: "user", status: "approved") }
  let!(:link) do
    ShareLink.create!(token: ShareLink.generate_token, folder_path: "/共有",
                      issued_by: a, issued_at: Time.current)
  end

  around do |example|
    FileUtils.rm_rf(ShareCollage::DIR)
    example.run
    FileUtils.rm_rf(ShareCollage::DIR)
  end

  def photo!(path)
    jpeg = (Vips::Image.black(320, 240, bands: 3) + [ 200, 50, 50 ]).cast(:uchar).jpegsave_buffer
    Photo.create!(user: a, folder_path: path, file_name: "p.jpg", title: "p", taken_at: Time.current).tap do |p|
      p.image.attach(io: StringIO.new(jpeg), filename: "p.jpg", content_type: "image/jpeg")
    end
  end

  it "認証なしで 1200x630 の JPEG を返す (Discord 等のクローラが取得できる)" do
    photo!("/共有")
    photo!("/共有/花火")

    get "/api/v1/g/#{link.token}/og_image"

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/jpeg")
    image = Vips::Image.new_from_buffer(response.body, "")
    expect([ image.width, image.height ]).to eq([ 1200, 630 ])
  end

  it "共有ルートの外には出られず、失効したリンクや写真の無いフォルダは 404" do
    photo!("/共有")
    photo!("/秘密")

    get "/api/v1/g/#{link.token}/og_image", params: { sub: "../秘密" }
    expect(response).to have_http_status(:not_found)

    get "/api/v1/g/#{link.token}/og_image", params: { sub: "無いフォルダ" }
    expect(response).to have_http_status(:not_found)

    link.update!(revoked_at: Time.current, revoked_by: a, revoked_reason: "manual")
    get "/api/v1/g/#{link.token}/og_image"
    expect(response).to have_http_status(:not_found)
  end
end
