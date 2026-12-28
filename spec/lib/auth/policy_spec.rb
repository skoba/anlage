require "rails_helper"

# 役割と操作の対応（skoba/anlage#376、docs/design/oidc-login-plan.md 4 節）。
# 読む操作は閲覧、書く操作は記録、テンプレートの登録と職員の役割は管理。
RSpec.describe Auth::Policy do
  def required(controller, action, method)
    described_class.required_role(controller_path: controller, action: action, request_method: method)
  end

  it "読む操作（GET）は閲覧" do
    expect(required("patients", "show", "GET")).to eq("viewer")
    expect(required("compositions", "show", "GET")).to eq("viewer")
    expect(required("openehr_rails/queries", "show", "GET")).to eq("viewer")
    expect(required("openehr_rails/openehr_api/compositions", "show", "GET")).to eq("viewer")
  end

  it "POST でも、読むだけの操作と患者の選択は閲覧" do
    expect(required("aql_records", "create", "POST")).to eq("viewer")
    expect(required("queries", "ask", "POST")).to eq("viewer")
    expect(required("openehr_rails/queries", "execute", "POST")).to eq("viewer")
    expect(required("patients", "select", "POST")).to eq("viewer")
    expect(required("patients", "deselect", "DELETE")).to eq("viewer")
    expect(required("form1", "register", "POST")).to eq("viewer")
  end

  it "記録の保存、修正、削除と、患者の作成は記録" do
    expect(required("compositions", "create", "POST")).to eq("recorder")
    expect(required("compositions", "update", "PATCH")).to eq("recorder")
    expect(required("compositions", "destroy", "DELETE")).to eq("recorder")
    expect(required("patients", "create", "POST")).to eq("recorder")
    expect(required("openehr_rails/openehr_api/compositions", "create", "POST")).to eq("recorder")
    expect(required("openehr_rails/fhir", "create", "POST")).to eq("recorder")
  end

  it "テンプレートの登録と、engine の管理画面の書き込み、職員の役割は管理" do
    expect(required("templates", "create", "POST")).to eq("admin")
    expect(required("templates", "preview", "POST")).to eq("admin")
    expect(required("openehr_rails/templates", "destroy", "DELETE")).to eq("admin")
    expect(required("openehr_rails/templates", "generate", "POST")).to eq("admin")
    expect(required("staff_members", "index", "GET")).to eq("admin")
    expect(required("staff_members", "update", "PATCH")).to eq("admin")
  end

  it "役割の上下: 管理は記録と閲覧を、記録は閲覧を兼ねる。役割なしは何もできない" do
    expect(described_class.allows?("admin", "recorder")).to be(true)
    expect(described_class.allows?("recorder", "viewer")).to be(true)
    expect(described_class.allows?("viewer", "recorder")).to be(false)
    expect(described_class.allows?(nil, "viewer")).to be(false)
  end
end
