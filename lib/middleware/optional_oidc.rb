require "omniauth"
require "omniauth_openid_connect"

# OIDC のログインの入口（skoba/anlage#376、docs/design/oidc-login-plan.md）。OIDC の設定（Auth.config）があるときだけ、
# OmniAuth の列（/auth/openid_connect と、その戻り先）を通す。無ければ素通しで、/auth/… は route が無いので 404。
# 認可コードの流れに PKCE を付け、ID 基盤の場所は発行者（issuer）の discovery から引く。
class OptionalOidc
  def initialize(app)
    @app = app
  end

  def call(env)
    config = Auth.config
    return @app.call(env) unless config.enabled?

    omniauth_app(config).call(env)
  end

  private

  # 設定ごとに 1 度だけ組む（spec は設定を差し替える）
  def omniauth_app(config)
    return @omniauth_app if @built_for.equal?(config)

    @built_for = config
    @omniauth_app = OmniAuth::Builder.new(@app) do
      provider :openid_connect,
               name: :openid_connect, issuer: config.issuer, discovery: true, scope: %i[openid profile],
               response_type: :code, pkce: true,
               client_options: { identifier: config.client_id, secret: config.client_secret,
                                 redirect_uri: config.redirect_uri }
    end
  end
end
