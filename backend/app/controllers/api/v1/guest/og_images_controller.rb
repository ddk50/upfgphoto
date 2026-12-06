module Api
  module V1
    module Guest
      # 共有リンクの OGP 画像 (ShareCollage)。クローラは認証できないのでトークンが capability。
      # 写真は共有ルートのサブツリー内からしか選ばれない (ADR-008/009)
      class OgImagesController < BaseController
        def show
          link = ShareLink.active.find_by!(token: params[:token])
          segments = params[:sub].to_s.split("/").map(&:strip).reject(&:empty?)
          raise ActiveRecord::RecordNotFound if segments.any? { |s| s == ".." }

          full = segments.empty? ? link.folder_path : "#{link.folder_path}/#{segments.join('/')}"
          collage = ShareCollage.for_folder(full)
          raise ActiveRecord::RecordNotFound if collage.empty?

          # URL に digest が入る (写真が変われば URL が変わる) ので長めにキャッシュしてよい
          expires_in 1.day, public: true
          send_file collage.path, type: "image/jpeg", disposition: "inline"
        end
      end
    end
  end
end
