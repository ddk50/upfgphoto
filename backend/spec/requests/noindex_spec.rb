require "rails_helper"

RSpec.describe "X-Robots-Tag: noindex のサイト全体付与 (ADR-027)" do
  let!(:a) { User.create!(name: "A", nickname: "a", role: "user", status: "approved") }
  let!(:link) do
    ShareLink.create!(token: ShareLink.generate_token, folder_path: "/共有",
                      issued_by: a, issued_at: Time.current)
  end
  let!(:photo) do
    p = Photo.create!(user: a, folder_path: "/共有", file_name: "1.jpg", title: "1.jpg",
                      taken_at: Time.current)
    p.image.attach(io: StringIO.new("fakejpeg"), filename: "1.jpg", content_type: "image/jpeg")
    p
  end

  it "共有リンクページ (/g/:token) に付く。OGP タグは従来どおり出る" do
    get "/g/#{link.token}"

    expect(response.headers["X-Robots-Tag"]).to eq("noindex")
    expect(response.body).to include("og:title")
  end

  it "ゲスト画像配信に付く (Google 画像検索対策。画像は meta タグ不可でヘッダが唯一の手段)" do
    get "/api/v1/g/#{link.token}/photos/#{photo.id}/image", params: { variant: "original" }

    expect(response).to have_http_status(:ok)
    expect(response.headers["X-Robots-Tag"]).to eq("noindex")
  end

  it "API 応答に付く (エラー応答含む)" do
    get "/api/v1/folders"

    expect(response).to have_http_status(:unauthorized)
    expect(response.headers["X-Robots-Tag"]).to eq("noindex")
  end

  it "public_file_server の静的ファイル配信に付く" do
    get "/robots.txt"

    expect(response).to have_http_status(:ok)
    expect(response.headers["X-Robots-Tag"]).to eq("noindex")
  end
end
