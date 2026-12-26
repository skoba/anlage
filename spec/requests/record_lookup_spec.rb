require "rails_helper"

# skoba/anlage#378: AQL 照会の結果の ID（記録の uid・EHR ID）から、画面を開く
RSpec.describe "ID から記録・患者の画面を開く（#378）", type: :request do
  let!(:template) { Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/ProblemList.opt").read).tap(&:save!) }
  let!(:patient) { select_patient }

  def save_problem
    post "/compositions/#{template.template_id}", params: { values: { "problem_diagnosis_at0002" => "高血圧症" } }
    Composition.order(:id).last
  end

  it "記録の uid は、最新の版の記録の画面に移る（版つきの uid でも）" do
    first = save_problem
    patch "/compositions/#{first.id}", params: { values: { "problem_diagnosis_at0002" => "本態性高血圧症" } }
    latest = Composition.order(:id).last

    [ first.uid, "#{first.uid}::anlage::1" ].each do |uid|
      get "/records/#{uid}"
      expect(response).to redirect_to("/compositions/#{latest.id}")
    end
  end

  it "原本の無い記録は、閲覧の画面に移る" do
    uid = save_problem.uid
    Composition.where(uid:).delete_all

    get "/records/#{uid}"

    expect(response).to redirect_to("/patients/#{patient.ehr_id}/records/#{uid}")
  end

  it "EHR ID は、患者の画面に移る。どちらでもない ID は 404" do
    get "/records/#{patient.ehr_id}"
    expect(response).to redirect_to("/patients/#{patient.ehr_id}")

    get "/records/#{SecureRandom.uuid}"
    expect(response).to have_http_status(:not_found)
  end
end
