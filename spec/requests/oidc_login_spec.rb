require "rails_helper"

# OIDC のログイン（skoba/anlage#376、docs/design/oidc-login-plan.md）。外の ID 基盤は、OmniAuth のテストモードで置き換える。
RSpec.describe "OIDC のログイン", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:issuer) { "https://idp.example.test/realms/anlage" }
  let(:config) do
    Auth::Config.new(issuer: issuer, client_id: "anlage", client_secret: "s3cret",
                     redirect_uri: "http://www.example.com/auth/openid_connect/callback", admin_subjects: %w[sub-admin])
  end

  around do |example|
    original = Auth.config
    OmniAuth.config.test_mode = true
    example.run
  ensure
    Auth.config = original
    OmniAuth.config.test_mode = false
    OmniAuth.config.mock_auth[:openid_connect] = nil
  end

  def sign_in(subject: "sub-1", name: "山田 太郎")
    OmniAuth.config.mock_auth[:openid_connect] =
      OmniAuth::AuthHash.new(provider: "openid_connect", uid: subject, info: { name: name })
    post "/auth/openid_connect"
    follow_redirect!
  end

  def staff(subject = "sub-1")
    StaffMember.find_by(issuer: issuer, subject: subject)
  end

  context "設定が無いとき" do
    # regression pin: いまと同じ（ログインなし）
    it "ログインなしで画面が開く" do
      get "/patients"

      expect(response).to have_http_status(:ok)
    end

    it "ログインの画面と入口は無い（404）" do
      get "/login"
      expect(response).to have_http_status(:not_found)

      post "/auth/openid_connect"
      expect(response).to have_http_status(:not_found)
    end
  end

  context "設定があるとき" do
    before { Auth.config = config }

    it "未ログインの画面は、ログインへ送られる" do
      get "/patients"

      expect(response).to redirect_to("/login")
    end

    it "engine の画面も、ログインへ送られる。API（JSON）は 401" do
      get "/openehr/query"
      expect(response).to redirect_to("/login")

      get "/openehr/v1/ehr", params: { subject_id: "x", subject_namespace: "anlage" }
      expect(response).to have_http_status(:unauthorized)
    end

    it "/up（ヘルスチェック）と、ログインの画面はかけない" do
      get "/up"
      expect(response).to have_http_status(:ok)

      get "/login"
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('action="/auth/openid_connect"').and include('method="post"')
    end

    it "ID 基盤で認証して戻ると、職員の行ができる。記録に書く ID は UUID で、sub ではない" do
      sign_in

      expect(staff).to have_attributes(display_name: "山田 太郎", role: nil, active: true)
      expect(staff.uid).to match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)
      expect(staff.last_signed_in_at).to be_present
    end

    it "同じ利用者の 2 度目のログインで、行が増えない。氏名はいまのものに直す" do
      sign_in
      sign_in(name: "山田 花子")

      expect(StaffMember.where(issuer: issuer, subject: "sub-1").count).to eq(1)
      expect(staff.display_name).to eq("山田 花子")
    end

    it "はじめての人は役割なしで、何も見えない（403）" do
      sign_in
      get "/patients"

      expect(response).to have_http_status(:forbidden)
      expect(response.body).to include("役割がまだ付いていません")
    end

    it "環境変数で名指しした利用者は、最初から管理" do
      sign_in(subject: "sub-admin")

      expect(staff("sub-admin").role).to eq("admin")
    end

    it "閲覧は見られるが、患者を作れない" do
      sign_in
      staff.update!(role: "viewer")

      get "/patients"
      expect(response).to have_http_status(:ok)

      expect { post "/patients", params: { patient: { subject_id: "p-oidc-1" } } }
        .not_to change(OpenehrRails::Rm::Ehr, :count)
      expect(response).to have_http_status(:forbidden)
    end

    it "記録は患者を作れるが、テンプレートを登録できない" do
      sign_in
      staff.update!(role: "recorder")

      expect { post "/patients", params: { patient: { subject_id: "p-oidc-2" } } }
        .to change(OpenehrRails::Rm::Ehr, :count).by(1)

      post "/templates", params: {}
      expect(response).to have_http_status(:forbidden)
    end

    it "無効にした職員は、ログインしても入れない" do
      sign_in
      staff.update!(role: "viewer", active: false)
      sign_in
      get "/patients"

      expect(response).to redirect_to("/login")
    end

    it "操作が無いまま時間が過ぎると、ログインへ送られる" do
      sign_in
      staff.update!(role: "viewer")
      get "/patients"
      expect(response).to have_http_status(:ok)

      travel_to(31.minutes.from_now) { get "/patients" }

      expect(response).to redirect_to("/login")
    end

    it "ログアウトすると、ログインへ送られる" do
      sign_in
      staff.update!(role: "viewer")
      delete "/logout"
      get "/patients"

      expect(response).to redirect_to("/login")
    end

    it "ID 基盤が失敗を返したら、ログインの画面に戻して知らせる" do
      OmniAuth.config.mock_auth[:openid_connect] = :invalid_credentials
      post "/auth/openid_connect"
      follow_redirect! # /auth/openid_connect/callback
      follow_redirect! while response.redirect?

      expect(response.body).to include("ログインできませんでした")
    end

    it "画面に、ログイン中の職員の氏名とログアウトが出る" do
      sign_in
      staff.update!(role: "viewer")
      get "/patients"

      expect(response.body).to include("山田 太郎").and include('action="/logout"')
    end
  end

  it "職員の表にパスワードの列が無い" do
    expect(StaffMember.column_names.grep(/password|secret|digest/)).to be_empty
  end
end
