# ログインセッションは最終アクセスから 30 日で失効する (アクセスのたびに延長)。
# 期限なし (ブラウザセッション Cookie) だと iOS が Safari を終了するたびに再ログインになるため。
# Ban・期限切れ・承認取り消しは Cookie と無関係に毎リクエスト判定される (require_approved)。
# key を省略すると既定の "_session_id" に変わり既存セッションが全員ログアウトになるので、従来名を明示する
Rails.application.config.session_store :cookie_store, key: "_backend_session", expire_after: 30.days
