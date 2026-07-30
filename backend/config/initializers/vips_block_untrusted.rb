# ActiveStorage の variant 生成はデフォルトで libvips を通り（Photo#image の :small/:large、
# serves_photo_image.rb の .processed）、ユーザがアップロードした未信頼画像を処理する。
# 危険なローダ/デリゲートを無効化して RCE を防ぐ（CVE-2026-66066 "KindaRails2Shell" 対策の
# 多層防御。根本対策の Rails 8.1.3.1 と併用）。将来 variant_processor を vips 以外に変える場合は
# この前提が変わる点に注意。
#
# image_processing は vips を遅延ロードするため boot 時点では未 require のことがある。
# ここで明示 require し、block_untrusted が確実に有効になるようにする。
begin
  require "vips"
  Vips.block_untrusted(true) if Vips.respond_to?(:block_untrusted)
rescue LoadError
  # libvips 未導入の環境（variant を使わない構成）では何もしない
end
