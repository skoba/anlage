require "rails_helper"

# AQL 照会の結果の各行の、元になった記録（COMPOSITION）の uid。問い合わせが uid を選んでいなくても引く
RSpec.describe "AQL の結果の行と記録の対応", type: :request do
  let!(:template) { Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/ProblemList.opt").read).tap(&:save!) }
  let!(:patient) { select_patient }
  let!(:uids) { %w[高血圧症 糖尿病 喘息 糖尿病].map { |name| save_problem(name) } }

  name_path = "o/data[at0001]/items[at0002]/value/value"
  entry = "CONTAINS EVALUATION o[openEHR-EHR-EVALUATION.problem_diagnosis.v1]"

  def save_problem(name)
    post "/compositions/#{template.template_id}", params: { values: { "problem_diagnosis_at0002" => name } }
    Composition.order(:id).last.uid
  end

  def ask(q, parameters = {}) = post("/aql/records", params: { q:, query_parameters: parameters }, as: :json)
  def pairs = response.parsed_body["rows"].map(&:first).zip(response.parsed_body["records"])

  def original_rows(q, parameters = {})
    post "/openehr/v1/query/aql", params: { q:, query_parameters: parameters }, as: :json
    response.parsed_body["rows"]
  end

  it "uid を選ばない問い合わせの各行に、その記録の uid を返す。COMPOSITION の変数が無くてもよい" do
    [ "COMPOSITION c", "COMPOSITION" ].each do |composition|
      q = "SELECT #{name_path} AS name FROM EHR e CONTAINS #{composition} #{entry}"
      ask(q)

      expect(response).to have_http_status(:ok)
      expect(pairs).to eq([ [ "高血圧症", [ uids[0] ] ], [ "糖尿病", [ uids[1] ] ], [ "喘息", [ uids[2] ] ], [ "糖尿病", [ uids[3] ] ] ])
      expect(response.parsed_body["rows"]).to eq(original_rows(q))
    end
  end

  it "WHERE・パラメータ・ORDER BY・LIMIT・OFFSET・TOP があっても、行は元の結果と同じで、対応がずれない" do
    from = "FROM EHR e[ehr_id/value=$ehr_id] CONTAINS COMPOSITION c #{entry}"
    parameters = { ehr_id: patient.ehr_id }
    by_name = { "高血圧症" => [ uids[0] ], "喘息" => [ uids[2] ] }

    [ "SELECT #{name_path} AS name #{from} WHERE #{name_path} != '糖尿病' ORDER BY #{name_path} DESC LIMIT 1 OFFSET 1",
      "SELECT TOP 1 #{name_path} AS name #{from} WHERE #{name_path} != '糖尿病'" ].each do |q|
      ask(q, parameters)
      expect(pairs.size).to eq(1)
      expect(pairs.first.last).to eq(by_name.fetch(pairs.first.first))
      expect(response.parsed_body["rows"]).to eq(original_rows(q, parameters))
    end
  end

  it "DISTINCT でまとまった行には、元になった記録をすべて付ける。LIMIT は、まとめたあとの行に掛かる" do
    q = "SELECT DISTINCT #{name_path} AS name FROM EHR e CONTAINS COMPOSITION c #{entry} LIMIT 2"
    ask(q)

    expect(pairs).to eq([ [ "高血圧症", [ uids[0] ] ], [ "糖尿病", [ uids[1], uids[3] ] ] ])
    expect(response.parsed_body["rows"]).to eq(original_rows(q))
  end

  it "NOT CONTAINS の中の COMPOSITION でない側は、対応に影響しない" do
    ask("SELECT c/name/value AS name FROM EHR e CONTAINS COMPOSITION c NOT CONTAINS OBSERVATION")

    expect(response.parsed_body["records"]).to eq(uids.map { [ _1 ] })
  end

  it "集約の結果と、COMPOSITION の無い問い合わせには、対応を返さない" do
    [ "SELECT COUNT(*) AS n FROM EHR e CONTAINS COMPOSITION c", "SELECT e/ehr_id/value AS id FROM EHR e" ].each do |q|
      ask(q)
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to eq("rows" => [], "records" => [])
    end
  end

  it "読めない問い合わせと、値の無いパラメータは 422" do
    [ "SELECT", "SELECT c/name/value FROM EHR e[ehr_id/value=$ehr_id] CONTAINS COMPOSITION c" ].each do |q|
      ask(q)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to be_present
    end
  end

  it "engine を開けていなければ（production の既定）、403" do
    original = OpenehrRails.allow_unauthenticated_access
    OpenehrRails.allow_unauthenticated_access = false
    ask("SELECT c/name/value AS name FROM EHR e CONTAINS COMPOSITION c")
    expect(response).to have_http_status(:forbidden)
  ensure
    OpenehrRails.allow_unauthenticated_access = original
  end
end
