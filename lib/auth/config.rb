# OIDC のログインの設定（skoba/anlage#376、docs/design/oidc-login-plan.md 3 節）。
# 設定のとき（config/application.rb）に使うので、autoload の外に置く（autoload_lib の ignore に auth）。
module Auth
  # 環境変数から読んだ設定。ANLAGE_OIDC_* を与えなければ無効で、いまと同じ（ログインなし）。
  # 一部だけ与えたときと、Basic 認証と両方を与えたときは、起動を止める（かけたつもりで開いたまま動く状態を作らない）。
  class Config
    REQUIRED = {
      issuer: "ANLAGE_OIDC_ISSUER", client_id: "ANLAGE_OIDC_CLIENT_ID",
      client_secret: "ANLAGE_OIDC_CLIENT_SECRET", redirect_uri: "ANLAGE_OIDC_REDIRECT_URI"
    }.freeze
    DEFAULT_TIMEOUT_MINUTES = 30

    attr_reader :issuer, :client_id, :client_secret, :redirect_uri, :admin_subjects, :session_timeout

    def self.from_env(env = ENV)
      given = REQUIRED.transform_values { |name| env[name].presence }
      return new if given.values.none?

      missing = REQUIRED.values_at(*given.select { |_, value| value.nil? }.keys)
      raise ArgumentError, "OIDC の設定が足りない（#{missing.join('、')} が無い）" if missing.any?
      if env["ANLAGE_BASIC_AUTH_USERNAME"].present? || env["ANLAGE_BASIC_AUTH_PASSWORD"].present?
        raise ArgumentError, "Basic 認証と OIDC は、どちらか一方だけを設定する"
      end

      new(**given, admin_subjects: env["ANLAGE_OIDC_ADMIN_SUBJECTS"].to_s.split(",").map(&:strip).compact_blank,
                   session_timeout_minutes: timeout_minutes(env["ANLAGE_SESSION_TIMEOUT_MINUTES"]))
    end

    def self.timeout_minutes(value)
      return DEFAULT_TIMEOUT_MINUTES if value.blank?

      minutes = Integer(value, 10)
      raise ArgumentError, "ANLAGE_SESSION_TIMEOUT_MINUTES は 1 以上の数" unless minutes.positive?

      minutes
    end

    def initialize(issuer: nil, client_id: nil, client_secret: nil, redirect_uri: nil, admin_subjects: [],
                   session_timeout_minutes: DEFAULT_TIMEOUT_MINUTES)
      @issuer = issuer
      @client_id = client_id
      @client_secret = client_secret
      @redirect_uri = redirect_uri
      @admin_subjects = admin_subjects
      @session_timeout = session_timeout_minutes.minutes
    end

    def enabled?
      issuer.present?
    end
  end

  class << self
    # いまの設定。起動のときに環境変数から作る。spec は差し替える
    def config
      @config ||= Config.from_env
    end

    attr_writer :config
  end
end
