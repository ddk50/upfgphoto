module Api
  module V1
    class FoldersController < BaseController
      include RendersPhotos
      before_action :require_approved

      def show
        path = FolderPath.normalize(params[:path] || "/")
        fq = FolderQuery.new(current_user)
        return head :not_found unless fq.folder_visible?(path)

        rule = fq.resolver.resolve(path)
        owner = FolderOwner.find_by(folder_path: path)&.user
        blocker = AccessPolicy.edit_blocker(path, current_user)

        children = fq.children(path)
        # 子ごとの FolderOwner.find_by + user ロードは N+1 になるため一括ロード
        # (実測: 子16個で 70 クエリ → 一括化で 2 クエリ)
        child_owners = FolderOwner.includes(:user)
                                  .where(folder_path: children.map(&:path))
                                  .index_by(&:folder_path)

        render json: {
          path: path,
          name: FolderPath.name(path),
          breadcrumb: fq.breadcrumb(path),
          folders: children.map { |c| child_json(c, fq, child_owners) },
          photos: fq.direct_photos(path).map { |p| photo_json(p) },
          access: access_json(rule),
          owner: owner && { id: owner.id, name: owner.name, avatar_url: owner.avatar_url },
          is_owner: owner&.id == current_user.id,
          can_edit_access: AccessPolicy.can_edit_access?(path, current_user),
          edit_blocker: blocker && {
            folder_path: blocker[:folder_path],
            owner_name: blocker[:owner]&.name
          }
        }
      rescue ArgumentError
        head :bad_request
      end

      def rename
        path = FolderPath.normalize(params.require(:path))
        return head :not_found unless FolderQuery.new(current_user).folder_visible?(path)

        new_path = FolderRenamer.rename!(
          folder_path: path, new_name: params.require(:new_name), actor: current_user
        )
        render json: { path: new_path, name: FolderPath.name(new_path) }
      rescue FolderRenamer::Forbidden
        head :forbidden
      rescue FolderRenamer::Conflict
        head :conflict
      rescue FolderRenamer::InvalidName
        head :unprocessable_content
      rescue ArgumentError, ActionController::ParameterMissing
        head :bad_request
      end

      private

      def child_json(child, fq, owners)
        owner = owners[child.path]&.user
        grandchildren = fq.children(child.path)
        # 孫カードに使う写真と親カードのカバーが同じにならないよう選び直す
        sub_cover_ids = grandchildren.first(4).filter_map { |g| g.cover_photo&.id }
        cover = child.cover_photo
        if cover && sub_cover_ids.include?(cover.id)
          cover = fq.cover_photo_for(child.path, exclude_ids: sub_cover_ids)
        end
        {
          name: child.name,
          path: child.path,
          photo_count: child.photo_count,
          cover_url: cover_url(cover),
          # 詳細リストの撮影日時ソート用: 配下 (可視のみ) の最新の撮影日時 = 選び直す前のカバー写真の日時
          latest_taken_at: child.cover_photo&.taken_at,
          mode: fq.resolver.effective_mode(child.path),
          owner: owner && { id: owner.id, name: owner.name, avatar_url: owner.avatar_url },
          is_mine_owner: owner&.id == current_user.id,
          # モバイルの階層モザイク用: 孫フォルダのサマリ (先頭のみ) と総数
          subfolder_count: grandchildren.size,
          subfolders: grandchildren.first(4).map do |g|
            { name: g.name, path: g.path, photo_count: g.photo_count,
              cover_url: cover_url(g.cover_photo) }
          end
        }
      end

      def access_json(rule)
        mode = rule&.mode || "everyone"
        json = { mode: mode, source: rule&.folder_path || "/" }
        if rule&.restricted_mode?
          json[:member_ids] = rule.access_rule_members.map(&:user_id)
        end
        if rule&.guest_mode?
          json[:share_token] = ShareLink.active.find_by(folder_path: rule.folder_path)&.token
        end
        json
      end
    end
  end
end
