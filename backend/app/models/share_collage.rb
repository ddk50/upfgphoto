require "vips"

# 共有リンク (/g/:token) の OGP 画像。Discord 等でリンクを展開したときに複数枚が見えるよう、
# フォルダの写真を最大 4 枚、1200x630 の 1 枚に並べる (og:image はサービスによって 1 枚しか
# 使わないので、複数タグではなく合成する)。
#
#   1 枚: 全面 / 2 枚: 左右 / 3 枚: 左に大 1 + 右に小 2 / 4 枚: 左に大 1 + 右に小 3
#
# 合成結果は写真の組み合わせごとのファイルに保存して使い回す (tmp/ なのでデプロイで消えて作り直される)
class ShareCollage
  WIDTH = 1200
  HEIGHT = 630
  GAP = 4
  MAX_PHOTOS = 4
  # 3 枚以上のとき左の大きい写真の幅 (左右 6:4)。Discord のカードは幅 400px 強なので、
  # 右列を細くすると小さい写真が何の写真か分からなくなる
  BIG_WIDTH = 716
  # レイアウトや画質を変えたら上げる (ファイル名と og:image の URL が変わり、Discord 等のキャッシュも更新される)
  VERSION = 1
  DIR = Rails.root.join("tmp/share_collages")

  attr_reader :photos

  # folder_path の写真から選ぶ: 直下の写真を優先し、足りなければサブフォルダの表紙で埋める。
  # 共有リンクの閲覧範囲 (サブツリー全体が見える) と同じく可視性の絞り込みはしない
  def self.for_folder(folder_path)
    direct = spread_direct_photos(folder_path)
    covers = FolderQuery.new(nil, resolver: EffectiveAccessResolver::AllVisible.new)
                        .children(folder_path).filter_map(&:cover_photo).select { |p| p.image.attached? }
    new((direct + covers).uniq(&:id).first(MAX_PHOTOS))
  end

  # 直下の写真 (新しい順) から間隔をあけて最大 4 枚。先頭 (大きい枠) は最新。
  # 新しい順の先頭 4 枚だと連写の似た写真ばかりになりがちなため、フォルダ全体から散らして選ぶ
  def self.spread_direct_photos(folder_path)
    ids = Photo.kept.where(folder_path: folder_path).joins(:image_attachment)
               .order(taken_at: :desc, id: :desc).pluck(:id)
    picked = spread_indexes(ids.size, MAX_PHOTOS).map { |i| ids[i] }
    Photo.with_attached_image.where(id: picked).index_by(&:id).values_at(*picked)
  end

  # 0...total から count 個を等間隔に (先頭は必ず 0)。例: total=8, count=4 → [0, 2, 4, 6]
  def self.spread_indexes(total, count)
    return (0...total).to_a if total <= count

    Array.new(count) { |i| i * total / count }
  end

  def initialize(photos)
    @photos = photos
  end

  def empty?
    photos.empty?
  end

  # 写真の組み合わせが変われば変わる。og:image の URL に含めてキャッシュを分ける
  def digest
    @digest ||= Digest::SHA256.hexdigest([ VERSION, *photos.map { |p| p.image.blob.key } ].join(":"))[0, 16]
  end

  # 合成済みの JPEG のパス (無ければ作る)
  def path
    file = DIR.join("#{digest}.jpg")
    return file if file.exist?

    FileUtils.mkdir_p(DIR)
    tmp = DIR.join("#{digest}.#{SecureRandom.hex(4)}.tmp")
    File.binwrite(tmp, render)
    File.rename(tmp, file) # 同時リクエストでも書きかけのファイルを配らない
    file
  end

  # 位置と大きさ [x, y, w, h] の一覧 (写真の枚数ごとのレイアウト)
  def self.layout(count)
    right_x = BIG_WIDTH + GAP
    right_w = WIDTH - right_x
    case count
    when 1 then [ [ 0, 0, WIDTH, HEIGHT ] ]
    when 2
      half = (WIDTH - GAP) / 2
      [ [ 0, 0, half, HEIGHT ], [ half + GAP, 0, WIDTH - half - GAP, HEIGHT ] ]
    else
      smalls = count - 1
      small_h = (HEIGHT - GAP * (smalls - 1)) / smalls
      [ [ 0, 0, BIG_WIDTH, HEIGHT ] ] + Array.new(smalls) do |i|
        y = i * (small_h + GAP)
        [ right_x, y, right_w, i == smalls - 1 ? HEIGHT - y : small_h ]
      end
    end
  end

  private

  def render
    canvas = Vips::Image.black(WIDTH, HEIGHT, bands: 3)
    self.class.layout(photos.size).zip(photos).each do |(x, y, w, h), photo|
      canvas = canvas.insert(tile(photo, w, h), x, y)
    end
    # strip: 元写真の EXIF (位置情報など) を合成画像に持ち込まない
    canvas.cast(:uchar).jpegsave_buffer(Q: 82, strip: true)
  end

  # 原本から w x h に切り抜いた縮小画像。thumbnail は JPEG の縮小読み込みと EXIF の向き補正をしてくれる
  def tile(photo, width, height)
    image = Vips::Image.thumbnail(original_path(photo), width, height: height, crop: :attention)
    image = image.flatten(background: [ 0, 0, 0 ]) if image.has_alpha?
    image.colourspace(:srgb).extract_band(0, n: 3)
  end

  # ストレージは全環境 Disk (ADR-025)。原本を一時ファイルへ丸ごとコピーせず直接開く
  def original_path(photo)
    ActiveStorage::Blob.service.path_for(photo.image.blob.key)
  end
end
