require "rails_helper"

# OIDC の設定（skoba/anlage#376、docs/design/oidc-login-plan.md 3 節）。環境変数から読み、
# 与えなければ無効（いまと同じ）。半端な設定と、Basic 認証との併用は、起動を止める。
RSpec.describe Auth::Config do
  let(:full) do
    { "ANLAGE_OIDC_ISSUER" => "https://idp.example.test/realms/anlage", "ANLAGE_OIDC_CLIENT_ID" => "anlage",
      "ANLAGE_OIDC_CLIENT_SECRET" => "s3cret", "ANLAGE_OIDC_REDIRECT_URI" => "https://anlage.example.test/auth/openid_connect/callback" }
  end

  it "何も与えなければ無効" do
    expect(described_class.from_env({})).not_to be_enabled
  end

  it "空の文字列は、与えていないものとして扱う" do
    expect(described_class.from_env(full.transform_values { "" })).not_to be_enabled
  end

  it "4 つを与えれば有効で、時間切れの既定は 30 分" do
    config = described_class.from_env(full)

    expect(config).to be_enabled
    expect([ config.issuer, config.client_id, config.session_timeout ]).to eq([ full["ANLAGE_OIDC_ISSUER"], "anlage", 30.minutes ])
  end

  it "一部だけを与えたら、足りない名前を挙げて起動を止める" do
    expect { described_class.from_env(full.except("ANLAGE_OIDC_CLIENT_SECRET")) }
      .to raise_error(ArgumentError, /ANLAGE_OIDC_CLIENT_SECRET/)
  end

  it "Basic 認証と両方を与えたら、起動を止める" do
    env = full.merge("ANLAGE_BASIC_AUTH_USERNAME" => "demo", "ANLAGE_BASIC_AUTH_PASSWORD" => "pw")

    expect { described_class.from_env(env) }.to raise_error(ArgumentError, /Basic 認証と OIDC/)
  end

  it "最初の管理の利用者番号（sub）を、カンマ区切りで受け取る" do
    config = described_class.from_env(full.merge("ANLAGE_OIDC_ADMIN_SUBJECTS" => "sub-1, sub-2"))

    expect(config.admin_subjects).to eq(%w[sub-1 sub-2])
  end

  it "時間切れの分を変えられる。数でなければ起動を止める" do
    expect(described_class.from_env(full.merge("ANLAGE_SESSION_TIMEOUT_MINUTES" => "10")).session_timeout).to eq(10.minutes)
    expect { described_class.from_env(full.merge("ANLAGE_SESSION_TIMEOUT_MINUTES" => "abc")) }.to raise_error(ArgumentError)
  end
end
