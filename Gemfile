source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.3", ">= 8.1.3.1"
# json 3.0 (2026-09-08) changed JSON.parse's arity; ActiveSupport::JSON.decode as of
# activesupport 8.1.3.1 still passes its options positionally, so every json-column
# read (templates.web_template / pathcards, compositions) raises
# ArgumentError (wrong number of arguments (given 2, expected 1)).
# Same pin as openehr-rails#40 / its generated-app template (0.7.0).
# Drop once a Rails patch release carries the fix (docs/backlog.md 9項).
gem "json", "< 4"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use sqlite3 as the database for Active Record
gem "sqlite3", ">= 2.1"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Build JSON APIs with ease [https://github.com/rails/jbuilder]
gem "jbuilder"

# Claude API の公式の SDK（文で問う。docs/nl-query.md）。既定はオフで、ANLAGE_LLM=anthropic と鍵がそろったときだけ使う。
# 起動のときには読み込まない（require: false）。使うところ（Llm::Adapters::Anthropic）で読む
gem "anthropic", require: false

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
# gem "bcrypt", "~> 3.1.7"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Use the database-backed adapters for Rails.cache, Active Job, and Action Cable
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Deploy this application anywhere as a Docker container [https://kamal-deploy.org]
gem "kamal", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

# Use Active Storage variants [https://guides.rubyonrails.org/active_storage_overview.html#transforming-images]
# Kept on 1.x on purpose: image_processing 2.x made ruby-vips a soft dependency and
# re-raises the missing-libvips LoadError with a message Rails 8.1's Active Storage
# engine does not recognise (it only swallows /libvips/ or /image_processing/), so
# the app cannot boot on a machine without libvips (dependabot #24, docs/backlog.md).
gem "image_processing", "~> 2.2"

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false

  gem "rspec-rails"
  gem "capybara"
  gem "selenium-webdriver"
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
end
gem "openehr-rails", "~> 0.4"

# OIDC のログイン（skoba/anlage#376、docs/design/oidc-login-plan.md 7.1）。Anlage はパスワードを持たず、外の ID 基盤に任せる。
# 設定（ANLAGE_OIDC_*）を与えたときだけ使う。与えなければ、いまと同じ（ログインなし）
gem "omniauth_openid_connect", "~> 0.8.2"
# ログインの開始を POST だけにして CSRF のトークンを確かめる（omniauth 2 の既定の対策を Rails のトークンにつなぐ）
gem "omniauth-rails_csrf_protection", "~> 2.0"
