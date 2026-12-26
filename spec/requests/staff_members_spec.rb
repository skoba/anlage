require "rails_helper"

# 職員の役割を付ける画面（skoba/anlage#376、docs/design/oidc-login-plan.md 3 節の 5）。管理だけが使う。
RSpec.describe "職員の役割", type: :request do
  let(:issuer) { "https://idp.example.test/realms/anlage" }
  let(:config) do
    Auth::Config.new(issuer: issuer, client_id: "anlage", client_secret: "s3cret",
                     redirect_uri: "http://www.example.com/auth/openid_connect/callback", admin_subjects: %w[sub-admin])
  end
  let!(:newcomer) { StaffMember.create!(issuer: issuer, subject: "sub-new", display_name: "新人 花子") }

  around do |example|
    original = Auth.config
    OmniAuth.config.test_mode = true
    Auth.config = config
    example.run
  ensure
    Auth.config = original
    OmniAuth.config.test_mode = false
    OmniAuth.config.mock_auth[:openid_connect] = nil
  end

  def sign_in(subject:, name:)
    OmniAuth.config.mock_auth[:openid_connect] =
      OmniAuth::AuthHash.new(provider: "openid_connect", uid: subject, info: { name: name })
    post "/auth/openid_connect"
    follow_redirect!
  end

  context "管理がログインしているとき" do
    before { sign_in(subject: "sub-admin", name: "管理 一郎") }

    it "職員の一覧に、氏名と役割が出る" do
      get "/staff_members"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("職員").and include("新人 花子").and include("役割なし").and include("管理 一郎")
    end

    it "役割を付けられる" do
      patch "/staff_members/#{newcomer.id}", params: { staff_member: { role: "recorder" } }

      expect(response).to redirect_to("/staff_members")
      expect(newcomer.reload.role).to eq("recorder")
    end

    it "役割を外せる（役割なしに戻す）。無効にもできる" do
      newcomer.update!(role: "viewer")
      patch "/staff_members/#{newcomer.id}", params: { staff_member: { role: "", active: "0" } }

      expect(newcomer.reload).to have_attributes(role: nil, active: false)
    end

    it "表に無い役割は受け付けない" do
      patch "/staff_members/#{newcomer.id}", params: { staff_member: { role: "root" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(newcomer.reload.role).to be_nil
    end

    it "有効な管理が 1 人もいなくなる変更は、受け付けない" do
      admin = StaffMember.find_by(subject: "sub-admin")
      patch "/staff_members/#{admin.id}", params: { staff_member: { role: "viewer" } }

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("有効な管理が 1 人もいなくなります")
      expect(admin.reload.role).to eq("admin")
    end
  end

  it "記録の役割では、職員の画面は開けない" do
    sign_in(subject: "sub-rec", name: "記録 次郎")
    StaffMember.find_by(subject: "sub-rec").update!(role: "recorder")

    get "/staff_members"
    expect(response).to have_http_status(:forbidden)

    patch "/staff_members/#{newcomer.id}", params: { staff_member: { role: "admin" } }
    expect(response).to have_http_status(:forbidden)
    expect(newcomer.reload.role).to be_nil
  end

  it "設定が無いときは、職員の画面は無い（404）" do
    Auth.config = Auth::Config.new

    get "/staff_members"
    expect(response).to have_http_status(:not_found)
  end
end
