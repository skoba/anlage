require "rails_helper"

# skoba/anlage#344（R-20261130-3 の 3。ゲート報告 docs/reports/partial-date-gate.md の 1 節、案 1）:
# 月まで・年までの発症日時は、帳票の検査（Opt::FormValidator）は通るのに、保存で ArgumentError になっていた。
# 帳票から保存でき、書いた文字のまま入る。帳票は ProblemList.opt（CKM 由来の実物）、発症日時は at0077（DV_DATE_TIME）。
RSpec.describe "月まで・年までの日時を、帳票から保存する（#344）", type: :request do
  let!(:template) { Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/ProblemList.opt").read).tap(&:save!) }
  let!(:patient) { OpenehrRails::Rm::Ehr.create!(ehr_id: SecureRandom.uuid, subject_id: "P-0001", subject_namespace: "anlage") }

  before { post "/patients/#{patient.ehr_id}/select" }

  def saved_onset(onset)
    post "/compositions/#{template.template_id}", params: { values: { "problem_diagnosis_at0002" => "狭心症", "problem_diagnosis_at0077" => onset } }
    expect(response).to have_http_status(:found)

    OpenehrRails::Rm::Composition.latest.find_by!(uid: Composition.order(:id).last.uid)
      .to_canonical_hash.deep_stringify_keys.dig("content", 0, "data", "items")
      .find { |item| item["archetype_node_id"] == "at0077" }.dig("value", "value")
  end

  it "月まで（2025-10）は、そのまま保存される" do
    expect(saved_onset("2025-10")).to eq("2025-10")
  end

  it "年まで（2025）は、そのまま保存される" do
    expect(saved_onset("2025")).to eq("2025")
  end

  it "日付だけ（2025-10-01）は、これまでどおり保存される" do
    expect(saved_onset("2025-10-01")).to eq("2025-10-01")
  end
end
