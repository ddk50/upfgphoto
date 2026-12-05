require "rails_helper"
require Rails.root.join("db/migrate/20261205231457_clear_legacy_twitter_avatars")

RSpec.describe ClearLegacyTwitterAvatars do
  it "Twitter のアイコン URL だけを消し、Google のアイコンは残す" do
    tw = User.create!(name: "旧", nickname: "tw", role: "user", status: "approved",
                      avatar_url: "http://pbs.twimg.com/profile_images/1/x_normal.jpg")
    tw_default = User.create!(name: "旧2", nickname: "tw2", role: "user", status: "approved",
                              avatar_url: "https://abs.twimg.com/sticky/default_profile_images/default_profile_normal.png")
    google = User.create!(name: "新", nickname: "g", role: "user", status: "approved",
                          avatar_url: "https://lh3.googleusercontent.com/a/x")

    ActiveRecord::Migration.suppress_messages { described_class.new.up }

    expect(tw.reload.avatar_url).to be_nil
    expect(tw_default.reload.avatar_url).to be_nil
    expect(google.reload.avatar_url).to eq("https://lh3.googleusercontent.com/a/x")
  end
end
