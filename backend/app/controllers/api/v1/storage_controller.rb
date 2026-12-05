module Api
  module V1
    class StorageController < BaseController
      before_action :require_approved

      # used = uprun の写真 (原本 + 生成済み variant) の合計。
      # total = STORAGE_QUOTA_BYTES があればそれを上限に、無ければ used + ディスクの実際の空き
      # (= uprun がまだ増やせる上限。ディスクは他サービスと共有なので固定値にしない)
      def show
        used = ActiveStorage::Blob.sum(:byte_size)
        render json: { total_bytes: total_bytes(used), used_bytes: used }
      end

      private

      def total_bytes(used)
        quota = ENV["STORAGE_QUOTA_BYTES"].presence
        return Integer(quota) if quota

        available = StorageCapacity.available_bytes
        if available.nil?
          Rails.logger.warn("StorageCapacity: ディスクの空き容量を取得できませんでした")
          return used
        end
        used + available
      end
    end
  end
end
