require "net/http"

# 運用通知を Discord の Webhook へ投稿する (ADR-022 追補: trash:purge の結果通知)。
# URL は秘密情報なので ENV["DISCORD_WEBHOOK_URL"] (prod.envs) からのみ読む。未設定なら何もしない。
# 通知の失敗で本処理を失敗させないため、例外は握りつぶして false を返す
class DiscordNotifier
  def self.post(content, url: ENV["DISCORD_WEBHOOK_URL"])
    return false if url.blank?

    uri = URI(url)
    res = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 10) do |http|
      http.post(uri.request_uri, { content: content.truncate(2000) }.to_json, "Content-Type" => "application/json")
    end
    return true if res.is_a?(Net::HTTPSuccess)

    warn "DiscordNotifier: HTTP #{res.code}"
    false
  rescue StandardError => e
    # URL (トークン入り) をログに出さないよう、例外クラスだけ記録する
    warn "DiscordNotifier: #{e.class}"
    false
  end
end
