# 旧システム (Twitter ログイン) から ETL で移した users.avatar_url は Twitter のプロフィール画像 URL で、
# 多くが既に 404 になり、写真一覧で投稿者アイコンの読み込みエラーが大量に出ていた。
# 消しておけば画面は頭文字の表示になり、Google でログインした時点で Google のアイコンが入る
class ClearLegacyTwitterAvatars < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE users SET avatar_url = NULL WHERE avatar_url LIKE '%twimg.com/%'"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
