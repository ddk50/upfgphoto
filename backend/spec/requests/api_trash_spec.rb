require "rails_helper"
require "rake"

RSpec.describe "ゴミ箱 (論理削除, ADR-022)" do
  let!(:a) { User.create!(name: "A", nickname: "a", role: "user", status: "approved") }
  let!(:b) { User.create!(name: "B", nickname: "b", role: "user", status: "approved") }
  let!(:admin) { User.create!(name: "管", nickname: "adm", role: "admin", status: "approved") }
  let!(:photo) do
    p = Photo.create!(user: a, folder_path: "/x", file_name: "1.jpg", title: "1",
                      taken_at: Time.current)
    p.image.attach(io: StringIO.new("fakejpeg"), filename: "1.jpg", content_type: "image/jpeg")
    p
  end

  describe "DELETE /api/v1/photos/:id (論理削除)" do
    it "ゴミ箱行きになり、一覧から消えるが実ファイルと DB 行は残る" do
      login_as(a)
      delete "/api/v1/photos/#{photo.id}"
      expect(response).to have_http_status(:no_content)

      expect(photo.reload).to be_trashed
      expect(photo.image).to be_attached # 実ファイル保持
      expect(ActiveStorage::Blob.count).to eq(1)

      get "/api/v1/folders", params: { path: "/x" }
      expect(response.parsed_body["photos"]).to be_empty
      get "/api/v1/my_photos"
      expect(response.parsed_body["total"]).to eq(0)
      get "/api/v1/photos/#{photo.id}"
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /api/v1/trash" do
    before { photo.trash! }

    it "本人には自分のゴミ箱が見える" do
      login_as(a)
      get "/api/v1/trash"
      body = response.parsed_body
      expect(body["photos"].map { |p| p["id"] }).to eq([ photo.id ])
      expect(body["photos"].first["purge_deadline"]).to be_present
      expect(body["retention_days"]).to eq(30)
    end

    it "他人には見えない / admin には全員分見える" do
      login_as(b)
      get "/api/v1/trash"
      expect(response.parsed_body["photos"]).to be_empty

      login_as(admin)
      get "/api/v1/trash"
      expect(response.parsed_body["photos"].size).to eq(1)
    end
  end

  describe "POST /api/v1/trash/:id/restore" do
    it "復元するとフォルダに戻る" do
      photo.trash!
      login_as(a)
      post "/api/v1/trash/#{photo.id}/restore"
      expect(photo.reload).not_to be_trashed

      get "/api/v1/folders", params: { path: "/x" }
      expect(response.parsed_body["photos"].size).to eq(1)
    end
  end

  describe "DELETE /api/v1/trash/:id (即時完全削除)" do
    it "DB 行と実ファイルが同期で消える" do
      photo.trash!
      login_as(a)
      expect { delete "/api/v1/trash/#{photo.id}" }
        .to change(Photo, :count).by(-1)
        .and change(ActiveStorage::Blob, :count).by(-1)
    end
  end

  describe "管理者が他人の写真をゴミ箱に入れたとき (ADR-022)" do
    # ゴミ箱の表示範囲は「誰が消したか」ではなく写真の所有者で決まる (本人 + admin は全員分)。
    # 復元は deleted_at を戻すだけで、誰が復元しても所有者は変わらない
    let!(:uploaded) do
      login_as(a)
      post "/api/v1/photos", params: { files: [ fake_jpg("a.jpg") ], folder_path: "/x" }
      Photo.find(response.parsed_body["photos"].first["id"])
    end

    before do
      login_as(admin)
      delete "/api/v1/photos/#{uploaded.id}"
      expect(response).to have_http_status(:no_content)
    end

    def trash_ids_for(user)
      login_as(user)
      get "/api/v1/trash"
      response.parsed_body["photos"].map { |p| p["id"] }
    end

    def expect_owned_by_a_and_back_in_folder
      expect(uploaded.reload).not_to be_trashed
      expect(uploaded.user).to eq(a)

      login_as(a)
      get "/api/v1/my_photos", params: { path: "/x" }
      expect(response.parsed_body["photos"].map { |p| p["id"] }).to include(uploaded.id)
      get "/api/v1/folders", params: { path: "/x" }
      restored = response.parsed_body["photos"].find { |p| p["id"] == uploaded.id }
      expect(restored["uploader"]["id"]).to eq(a.id)
    end

    it "所有者 A と管理者 X の両方のゴミ箱に表示され、無関係な一般ユーザには見えない" do
      expect(trash_ids_for(a)).to include(uploaded.id)
      expect(trash_ids_for(admin)).to include(uploaded.id)
      expect(trash_ids_for(b)).not_to include(uploaded.id)

      login_as(a)
      get "/api/v1/trash"
      in_trash = response.parsed_body["photos"].find { |p| p["id"] == uploaded.id }
      expect(in_trash["uploader"]["id"]).to eq(a.id)
    end

    it "所有者 A が復元すると、所有者は A のままフォルダに戻る" do
      login_as(a)
      post "/api/v1/trash/#{uploaded.id}/restore"
      expect(response).to have_http_status(:ok)

      expect_owned_by_a_and_back_in_folder
    end

    it "管理者 X が復元しても、所有者は X ではなく A のままフォルダに戻る" do
      login_as(admin)
      post "/api/v1/trash/#{uploaded.id}/restore"
      expect(response).to have_http_status(:ok)

      expect_owned_by_a_and_back_in_folder
      expect(trash_ids_for(a)).not_to include(uploaded.id)
      expect(trash_ids_for(admin)).not_to include(uploaded.id)
    end
  end

  describe "trash:purge (日次パージ)" do
    before { Rails.application.load_tasks unless Rake::Task.task_defined?("trash:purge") }

    it "保持期間を過ぎたものだけ完全削除する (実ファイル含む)" do
      old_photo = Photo.create!(user: a, folder_path: "/x", file_name: "old.jpg", title: "old",
                                taken_at: Time.current, deleted_at: 31.days.ago)
      old_photo.image.attach(io: StringIO.new("old"), filename: "old.jpg", content_type: "image/jpeg")
      recent = Photo.create!(user: a, folder_path: "/x", file_name: "r.jpg", title: "r",
                             taken_at: Time.current, deleted_at: 1.day.ago)

      Rake::Task["trash:purge"].execute

      expect(Photo.exists?(old_photo.id)).to be false
      expect(Photo.exists?(recent.id)).to be true
      expect(ActiveStorage::Blob.where(filename: "old.jpg")).to be_empty
      expect(photo.reload.image).to be_attached # ゴミ箱外は無傷
    end

    it "期限切れゴミ箱写真 (と、そのタグ関連) 以外は全テーブル・全カラム無変更 (ホワイトボックス)" do
      tag = Tag.create!(name: "思い出")
      old_photo = Photo.create!(user: a, folder_path: "/x", file_name: "old.jpg", title: "old",
                                taken_at: Time.current, deleted_at: 31.days.ago)
      old_photo.taggings.create!(tag: tag)
      recent = Photo.create!(user: a, folder_path: "/x", file_name: "r.jpg", title: "r",
                             taken_at: Time.current, deleted_at: 1.day.ago)
      recent.taggings.create!(tag: tag)
      photo.taggings.create!(tag: tag)

      before_state = snapshot
      Rake::Task["trash:purge"].execute

      # 期待値 = 事前状態から「期限切れ写真の行」と「その taggings」だけを除いたもの。
      # kept 写真・期限内ゴミ箱・タグ本体・ユーザ等は 1 カラムも変わらない
      expected = before_state.merge(
        Photo => before_state[Photo].reject { |r| r["id"] == old_photo.id },
        Tagging => before_state[Tagging].reject { |r| r["photo_id"] == old_photo.id }
      )
      expect(snapshot).to eq(expected)
      expect(Tag.exists?(tag.id)).to be true # タグ本体は他の写真が使っているので残る
    end

    describe "Discord 通知 (ADR-022)" do
      let!(:old_photo) do
        Photo.create!(user: a, folder_path: "/x", file_name: "old.jpg", title: "old",
                      taken_at: Time.current, deleted_at: 31.days.ago)
      end

      before { allow(DiscordNotifier).to receive(:post).and_return(true) }

      it "成功時は削除対象件数と削除件数を 1 回だけ投稿する" do
        Rake::Task["trash:purge"].execute

        expect(DiscordNotifier).to have_received(:post).once
        expect(DiscordNotifier).to have_received(:post).with(/完了 — 削除対象 1 件 \/ 完全削除 1 件/)
      end

      it "削除対象が無い日も「削除なし」を 1 回だけ投稿する" do
        old_photo.update!(deleted_at: 1.day.ago)

        Rake::Task["trash:purge"].execute

        expect(DiscordNotifier).to have_received(:post).once
        expect(DiscordNotifier).to have_received(:post).with(/削除対象 0 件 \(削除なし\)/)
      end

      it "途中で失敗したら失敗を 1 回だけ投稿し、例外は再送出する (cron に非ゼロ終了を返す)" do
        allow(Photo).to receive(:lock).and_raise(RuntimeError, "disk full")

        expect { Rake::Task["trash:purge"].execute }.to raise_error(RuntimeError, "disk full")
        expect(DiscordNotifier).to have_received(:post).once
        expect(DiscordNotifier).to have_received(:post).with(/失敗 — 削除対象 1 件のうち 0 件を削除.*disk full/)
        expect(Photo.exists?(old_photo.id)).to be true
      end

      it "通知自体が失敗してもパージは成功扱い (DiscordNotifier は例外を出さない)" do
        allow(DiscordNotifier).to receive(:post).and_call_original
        allow(Net::HTTP).to receive(:start).and_raise(SocketError)

        expect { Rake::Task["trash:purge"].execute }.not_to raise_error
        expect(Photo.exists?(old_photo.id)).to be false
      end
    end
  end
end
