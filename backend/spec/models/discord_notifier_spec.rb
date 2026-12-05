require "rails_helper"

RSpec.describe DiscordNotifier do
  let(:url) { "https://discord.com/api/webhooks/1/token" }

  it "URL 未設定なら通信せず false" do
    expect(Net::HTTP).not_to receive(:start)
    expect(described_class.post("hi", url: nil)).to be false
  end

  it "Webhook へ content を JSON で POST する" do
    http = instance_double(Net::HTTP)
    allow(Net::HTTP).to receive(:start).with("discord.com", 443, hash_including(use_ssl: true)).and_yield(http)
    expect(http).to receive(:post)
      .with("/api/webhooks/1/token", { content: "hi" }.to_json, "Content-Type" => "application/json")
      .and_return(Net::HTTPNoContent.new("1.1", "204", "No Content"))

    expect(described_class.post("hi", url: url)).to be true
  end

  it "通信エラーでも例外を出さず false (URL はログに出さない)" do
    allow(Net::HTTP).to receive(:start).and_raise(SocketError, "getaddrinfo #{url}")

    expect { expect(described_class.post("hi", url: url)).to be false }
      .to output("DiscordNotifier: SocketError\n").to_stderr
  end
end
