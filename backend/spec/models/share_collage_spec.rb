require "rails_helper"

RSpec.describe ShareCollage do
  let!(:a) { User.create!(name: "A", nickname: "a", role: "user", status: "approved") }

  around do |example|
    FileUtils.rm_rf(described_class::DIR)
    example.run
    FileUtils.rm_rf(described_class::DIR)
  end

  # 単色の JPEG 写真 (合成後の各枠の色で、どの写真がどこに置かれたかを見分ける)
  def photo!(path, color, taken_at:, size: [ 640, 480 ])
    jpeg = (Vips::Image.black(*size, bands: 3) + color).cast(:uchar).jpegsave_buffer
    Photo.create!(user: a, folder_path: path, file_name: "#{color.join('-')}.jpg", title: "p", taken_at: taken_at).tap do |p|
      p.image.attach(io: StringIO.new(jpeg), filename: "p.jpg", content_type: "image/jpeg")
    end
  end

  RED = [ 220, 30, 30 ].freeze
  GREEN = [ 30, 200, 30 ].freeze
  BLUE = [ 30, 30, 220 ].freeze
  YELLOW = [ 230, 220, 30 ].freeze

  def color_at(image, x, y)
    image.getpoint(x, y).first(3).map(&:round)
  end

  def expect_color(image, x, y, expected)
    color_at(image, x, y).zip(expected).each { |got, want| expect(got).to be_within(25).of(want) }
  end

  describe ".layout (大 1 + 小 3)" do
    (1..4).each do |count|
      it "#{count} 枚: 枠が画面 1200x630 に収まり、重ならない" do
        rects = described_class.layout(count)
        expect(rects.size).to eq(count)
        rects.each do |x, y, w, h|
          expect(x + w).to be <= 1200
          expect(y + h).to be <= 630
        end
        rects.combination(2).each do |(x1, y1, w1, h1), (x2, y2, w2, h2)|
          overlap = x1 < x2 + w2 && x2 < x1 + w1 && y1 < y2 + h2 && y2 < y1 + h1
          expect(overlap).to be false
        end
      end
    end
  end

  describe "合成画像" do
    it "直下の写真から間隔をあけて 4 枚選び (連写が並ばないように)、左に最新を大きく、右に残りを新しい順に上から並べる" do
      # 新しい順に 8 枚。選ばれるのは 1・3・5・7 番目 (0, 2, 4, 6)
      colors = [ RED, [ 250, 140, 0 ], BLUE, [ 120, 60, 20 ], GREEN, [ 200, 0, 200 ], YELLOW, [ 0, 200, 200 ] ]
      photos = colors.each_with_index.map { |c, i| photo!("/共有", c, taken_at: (i + 1).days.ago) }

      collage = described_class.for_folder("/共有")
      expect(collage.photos).to eq(photos.values_at(0, 2, 4, 6))

      image = Vips::Image.new_from_file(collage.path.to_s)
      expect([ image.width, image.height ]).to eq([ 1200, 630 ])
      expect_color(image, 358, 315, RED)    # 左の大きい枠 (幅 716 = 左右 6:4) = 最新
      expect_color(image, 960, 100, BLUE)   # 右上 = 3 番目に新しい
      expect_color(image, 960, 315, GREEN)  # 右中 = 5 番目
      expect_color(image, 960, 530, YELLOW) # 右下 = 7 番目
    end

    it "直下の写真が 4 枚以下ならすべて新しい順に使う" do
      photos = [ RED, GREEN, BLUE ].each_with_index.map { |c, i| photo!("/共有", c, taken_at: (i + 1).days.ago) }
      expect(described_class.for_folder("/共有").photos).to eq(photos)
    end

    it "直下の写真が足りなければサブフォルダの表紙で埋める" do
      photo!("/共有", RED, taken_at: 1.day.ago)
      photo!("/共有/花火", GREEN, taken_at: 2.days.ago)

      image = Vips::Image.new_from_file(described_class.for_folder("/共有").path.to_s)
      expect_color(image, 300, 315, RED)   # 左半分 = 直下
      expect_color(image, 900, 315, GREEN) # 右半分 = サブフォルダの表紙
    end

    it "元写真の EXIF (位置情報など) は合成画像に持ち込まない" do
      Photo.create!(user: a, folder_path: "/共有", file_name: "e.jpg", title: "e", taken_at: Time.current).tap do |p|
        p.image.attach(io: File.open(Rails.root.join("spec/fixtures/files/exif_iphone.jpg")),
                       filename: "e.jpg", content_type: "image/jpeg")
      end

      path = described_class.for_folder("/共有").path
      expect(File.open(path, "rb") { |f| ExifSummary.read(f) }).to eq([ nil, nil ])
    end

    it "写真の組み合わせが変われば digest (og:image の URL) が変わり、同じなら使い回す" do
      photo!("/共有", RED, taken_at: 1.day.ago)
      first = described_class.for_folder("/共有")
      expect(described_class.for_folder("/共有").digest).to eq(first.digest)

      photo!("/共有", GREEN, taken_at: Time.current)
      expect(described_class.for_folder("/共有").digest).not_to eq(first.digest)
    end
  end
end
