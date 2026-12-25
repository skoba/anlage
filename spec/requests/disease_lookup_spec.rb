require "rails_helper"
require_relative "../support/disease_lookup"

# 病名の欄で傷病名マスターを検索し、コードも一緒に保存する（用語サービスの 4 段。docs/design/terminology-service-plan.md 9 節）。
# 文言は docs/demo/ui-vocabulary.md の写し
RSpec.describe "病名の検索とコードの保存", type: :request do
  let(:key_number) { Terminology::Systems::DISEASE_KEY_NUMBER }

  def document = Nokogiri::HTML(response.body)
  def field_value(name) = document.at_css("[name='values[#{name}]']")&.[]("value")
  def values(name, code = nil) = { "problem_diagnosis_at0002" => name, "problem_diagnosis_at0002__code" => code, "problem_diagnosis_outcome_at0005" => "2026-12-01" }.compact
  def save(name, code = nil) = post("/compositions/jp_problem_list", params: { next: "form1", values: values(name, code) })
  def saved_name = Composition.last.rm_composition.dig("content", 0, "items", 0, "data", "items").find { _1["archetype_node_id"] == "at0002" }["value"]

  before { select_patient }

  context "マスターが入っているとき" do
    before { load_disease_master }

    it "帳票に、検索の欄と、選んだコードの入れ物を出す。値集合は OPT の URI" do
      lookup_template
      get "/forms/jp_problem_list"

      lookup = document.at_css("[data-controller='terminology-lookup']")
      expect(lookup["data-terminology-lookup-url-value"]).to eq("/fhir/r5/ValueSet/$expand")
      expect(lookup["data-terminology-lookup-value-set-value"]).to eq(Terminology::ValueSets::DISEASE_KEY_NUMBER)
      expect(lookup.at_css("input[type=text]")["name"]).to eq("values[problem_diagnosis_at0002]")
      expect(lookup.at_css("input[type=hidden]")["name"]).to eq("values[problem_diagnosis_at0002__code]")
      expect(document.css(".field-note").map(&:text)).to eq([ "文字を入れると候補が出ます。候補に無いときは、そのまま書けます（コードは付きません）" ])
    end

    it "選んだ病名を、体系・病名管理番号・基本名称の DV_CODED_TEXT で保存し、1 号用紙に名称を出し、修正の帳票に読み戻す" do
      lookup_template
      save("高血圧症", "20061593")
      follow_redirect!

      expect(document.at_css("tr.disease td").text.strip).to eq("高血圧症")
      expect(saved_name).to include("_type" => "DV_CODED_TEXT", "value" => "高血圧症")
      expect(saved_name["defining_code"]).to include("code_string" => "20061593", "terminology_id" => include("value" => key_number))

      get document.at_css("a.edit-disease")["href"]
      expect([ field_value("problem_diagnosis_at0002"), field_value("problem_diagnosis_at0002__code") ]).to eq(%w[高血圧症 20061593])

      patch "/compositions/#{Composition.last.id}", params: { next: "form1", values: values("２型糖尿病", "20050020") }
      expect(saved_name).to include("value" => "２型糖尿病", "defining_code" => include("code_string" => "20050020"))
    end

    it "記録の画面は、コードではなく名称を出す" do
      lookup_template
      save("高血圧症", "20061593")
      get "/compositions/#{Composition.last.id}"

      expect(document.css("dd").map { _1.text.strip }).to include("高血圧症")
    end

    it "候補から選ばずに書いた病名は、コードの無い DV_TEXT で保存し、修正もできる" do
      lookup_template
      save("原因不明の頭痛")

      expect(saved_name).to eq("_type" => "DV_TEXT", "value" => "原因不明の頭痛")
      get "/compositions/#{Composition.last.id}/edit"
      expect([ field_value("problem_diagnosis_at0002"), field_value("problem_diagnosis_at0002__code").to_s ]).to eq([ "原因不明の頭痛", "" ])
    end

    it "名称とコードが合わない、コードが無い体系の値は、保存しない。書いた値は帳票に残す" do
      lookup_template
      { %w[高血圧 20061593] => "名称が違う（正しい名称は「高血圧症」）", %w[高血圧症 12345678] => "コード 12345678 は #{key_number} に無い" }.each do |(name, code), message|
        save(name, code)
        expect(response).to have_http_status(:unprocessable_content)
        expect(document.at_css(".field-error-message").text).to eq(message)
        expect([ field_value("problem_diagnosis_at0002"), field_value("problem_diagnosis_at0002__code") ]).to eq([ name, code ])
      end
      expect(Composition.count).to eq(0)
    end

    it "DV_TEXT の代わりが無い欄は、候補から選ばないと保存しない" do
      lookup_template(alternatives: %w[DV_CODED_TEXT])
      get "/forms/jp_problem_list"
      expect(document.css(".field-note").map(&:text)).to eq([ "文字を入れて、候補から選んでください" ])

      save("原因不明の頭痛")
      expect(response).to have_http_status(:unprocessable_content)
      expect(document.at_css(".field-error-message").text).to eq("候補から選んでください")

      save("高血圧症", "20061593")
      expect(saved_name["_type"]).to eq("DV_CODED_TEXT")
    end
  end

  it "マスターが入っていなければ、いまの自由記載の欄のまま" do
    lookup_template
    get "/forms/jp_problem_list"

    expect(document.at_css("[data-controller='terminology-lookup']")).to be_nil
    save("高血圧症")
    expect(saved_name["_type"]).to eq("DV_TEXT")
  end
end
