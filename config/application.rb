require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_mailbox/engine"
require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

require_relative "../lib/middleware/optional_basic_auth"
# OIDC のログイン（skoba/anlage#376）。設定のときに使うので、autoload の外に置いて、ここで読む
require_relative "../lib/auth/config"
require_relative "../lib/auth/policy"
require_relative "../lib/auth/gate"
require_relative "../lib/middleware/optional_oidc"

module Anlage
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks middleware auth])

    # 任意の Basic 認証（skoba/anlage#163、docs/design/basic-auth-plan.md）。両方を与えたときだけかける
    config.middleware.use OptionalBasicAuth,
                          username: ENV["ANLAGE_BASIC_AUTH_USERNAME"], password: ENV["ANLAGE_BASIC_AUTH_PASSWORD"]

    # OIDC のログイン（skoba/anlage#376、docs/design/oidc-login-plan.md）。ANLAGE_OIDC_* を与えたときだけ働く。
    # 設定が半端なとき、Basic 認証と両方を与えたときは、ここで起動を止める
    Auth.config = Auth::Config.from_env
    config.middleware.use OptionalOidc

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # 記録の時刻を書く時刻帯（skoba/anlage#346、docs/design/record-time-zone-plan.md 2 節の案 A、R-20261129-1）。
    # 配備ごとに ANLAGE_TIME_ZONE で変える（例: UTC、Europe/Berlin）。既定は Asia/Tokyo
    config.time_zone = ENV["ANLAGE_TIME_ZONE"].presence || "Asia/Tokyo"
    # config.eager_load_paths << Rails.root.join("extras")

    # Don't generate system test files.
    config.generators.system_tests = nil
  end
end
