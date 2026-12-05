require "open3"

# 写真の保存先があるファイルシステムの空き容量。本番はディスクを他サービスと共有しているため
# (ADR-028)、固定の上限ではなく実際の空きから「あとどれだけアップロードできるか」を出す。
# Ruby 標準に statvfs が無いので df を使う。取得できなければ nil
class StorageCapacity
  def self.available_bytes(path = ActiveStorage::Blob.service.root)
    out, status = Open3.capture2("df", "-P", "-B1", "--", path.to_s)
    return nil unless status.success?

    # Filesystem 1-blocks Used Available Capacity Mounted-on
    Integer(out.lines.last.split[3], exception: false)
  rescue SystemCallError
    nil
  end
end
