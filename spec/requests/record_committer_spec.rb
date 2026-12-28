require "rails_helper"

# 記録を書いた人（skoba/anlage#376、docs/design/oidc-login-plan.md の段 3）。ログイン中の職員を、
# 記録の作成者（COMPOSITION.composer）と、版の変更者（CONTRIBUTION の committer）の両方に渡す（openehr-rails 0.18.0）。
RSpec.describe "記録を書いた人", type: :request do
  let(:issuer) { "https://idp.example.test/realms/anlage" }
  let(:config) do
    Auth::Config.new(issuer: issuer, client_id: "anlage", client_secret: "s3cret",
                     redirect_uri: "http://www.example.com/auth/openid_connect/callback", admin_subjects: %w[sub-admin])
  end
  let!(:template) { Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/ProblemList.opt").read).tap(&:save!) }

  around do |example|
    original = Auth.config
    OmniAuth.config.test_mode = true
    example.run
  ensure
    Auth.config = original
    OmniAuth.config.test_mode = false
    OmniAuth.config.mock_auth[:openid_connect] = nil
  end

  def document = Nokogiri::HTML(response.body)

  def sign_in(subject:, name:)
    OmniAuth.config.mock_auth[:openid_connect] =
      OmniAuth::AuthHash.new(provider: "openid_connect", uid: subject, info: { name: name })
    post "/auth/openid_connect"
    follow_redirect!
  end

  def save_problem(name)
    post "/compositions/#{template.template_id}", params: { values: { "problem_diagnosis_at0002" => name } }
    Composition.order(:id).last
  end

  def contributions(uid)
    OpenehrRails::Rm::Version.of_object(uid).order(:id).map(&:contribution)
  end

  context "職員がログインしているとき" do
    before do
      Auth.config = config
      sign_in(subject: "sub-admin", name: "管理 一郎")
      select_patient
    end

    let(:staff) { StaffMember.find_by!(issuer: issuer, subject: "sub-admin") }

    it "保存した版の変更者に、職員の氏名と ID が残る" do
      record = save_problem("高血圧症")

      contribution = contributions(record.uid).sole
      expect(contribution.committer_name).to eq("管理 一郎")
      expect(contribution.committer_id).to eq(staff.uid)
      expect(contribution.committer_namespace).to eq("anlage-staff")
    end

    it "記録の作成者（composer）に、職員の氏名と ID が入る" do
      record = save_problem("高血圧症")

      composer = OpenehrRails::Rm::Composition.latest.find_by!(uid: record.uid).to_canonical_hash.fetch("composer")
      expect(composer["name"]).to eq("管理 一郎")
      expect(composer.dig("external_ref", "id", "value")).to eq(staff.uid)
      expect(composer.dig("external_ref", "namespace")).to eq("anlage-staff")
      expect(record.rm_composition.dig("composer", "name")).to eq("管理 一郎")
    end

    it "別の職員が修正、削除すると、版ごとにその職員が残り、版の履歴に 2 人の氏名が出る" do
      other = StaffMember.create!(issuer: issuer, subject: "sub-2", display_name: "記録 花子", role: "recorder")
      record = save_problem("高血圧症")
      sign_in(subject: "sub-2", name: "記録 花子")
      select_patient
      patch "/compositions/#{record.id}", params: { values: { "problem_diagnosis_at0002" => "本態性高血圧症" } }
      second = Composition.order(:id).last
      delete "/compositions/#{second.id}"

      expect(contributions(record.uid).map(&:committer_name)).to eq([ "管理 一郎", "記録 花子", "記録 花子" ])
      expect(contributions(record.uid).map(&:committer_id)).to eq([ staff.uid, other.uid, other.uid ])
      expect(second.rm_composition.dig("composer", "name")).to eq("記録 花子")

      get "/compositions/#{second.id}"
      expect(document.css("ol.versions li").map { _1.text.squish }).to match(
        [ /\A版 1（.+、作成、管理 一郎）\z/, /\A版 2（.+、修正、記録 花子）（この版）\z/, /\A版 3（.+、削除、記録 花子）\z/ ]
      )
    end

    it "版の履歴に、版ごとの変更者が出る" do
      record = save_problem("高血圧症")
      patch "/compositions/#{record.id}", params: { values: { "problem_diagnosis_at0002" => "本態性高血圧症" } }
      second = Composition.order(:id).last
      delete "/compositions/#{second.id}"

      get "/compositions/#{second.id}"

      expect(document.css("ol.versions li").map { _1.text.squish }).to match(
        [ /\A版 1（.+、作成、管理 一郎）\z/, /\A版 2（.+、修正、管理 一郎）（この版）\z/, /\A版 3（.+、削除、管理 一郎）\z/ ]
      )
    end

    it "REST（/openehr/v1）からの保存にも、職員が残る" do
      canonical = OpenehrRails::Rm::Composition.latest.find_by!(uid: save_problem("高血圧症").uid).to_canonical_hash
      ehr = OpenehrRails::Rm::Ehr.find_by!(ehr_id: session[:ehr_id])

      post "/openehr/v1/ehr/#{ehr.ehr_id}/composition", params: canonical.to_json,
                                                         headers: { "CONTENT_TYPE" => "application/json", "ACCEPT" => "application/json" }

      expect(response).to have_http_status(:created)
      expect(OpenehrRails::Rm::Contribution.order(:id).last.committer_id).to eq(staff.uid)
    end
  end

  context "設定が無いとき" do
    before { select_patient }

    # regression pin: いまと同じ（ログインが無いので、だれが書いたかは分からない）
    it "変更者は unknown のままで、版の履歴に氏名は出ない" do
      record = save_problem("高血圧症")

      contribution = contributions(record.uid).sole
      expect(contribution.committer_name).to eq("unknown")
      expect(contribution.committer_id).to be_nil

      get "/compositions/#{record.id}"
      expect(document.css("ol.versions li").map { _1.text.squish }).to match([ /\A版 1（[^、]+、作成）（この版）\z/ ])
    end
  end
end
