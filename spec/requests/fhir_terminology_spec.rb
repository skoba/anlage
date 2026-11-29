require "rails_helper"

# 用語サービス 3 段: FHIR R5 の用語の操作の形の HTTP（skoba/anlage#324、R-20261129-10 の G6、計画書 3.2 節）。
# 2 段の口（Terminology.lookup・expand・validate_code）だけを呼ぶ。読むだけ。fixture は配られたマスターから抜き出した本物の行（#322）
RSpec.describe "FHIR の用語の操作（$lookup・$expand・$validate-code）", type: :request do
  let(:fixtures) { Rails.root.join("spec/fixtures/terminology") }
  let(:key_number) { Terminology::Systems::DISEASE_KEY_NUMBER }
  let(:key_numbers) { Terminology::ValueSets::DISEASE_KEY_NUMBER }

  def load_masters
    Terminology::Loader.call(kind: "disease", version: "2026-06-01", path: fixtures.join("b_20260601_extract.txt"), retired_path: fixtures.join("hb_20260601_extract.txt"))
    Terminology::Loader.call(kind: "modifier", version: "2026-06-01", path: fixtures.join("z_20260601_extract.txt"))
  end

  def body = JSON.parse(response.body)
  def parameter(name) = body["parameter"].find { _1["name"] == name }

  context "マスターを入れていないとき" do
    it "$lookup は 404 の OperationOutcome（入っていない）" do
      get "/fhir/r5/CodeSystem/$lookup", params: { system: key_number, code: "20050020" }

      expect(response).to have_http_status(:not_found)
      expect(response.media_type).to eq("application/fhir+json")
      expect(body).to include("resourceType" => "OperationOutcome")
      expect(body.dig("issue", 0, "diagnostics")).to match(/入っていない/)
    end

    it "$expand は、候補の無い ValueSet" do
      get "/fhir/r5/ValueSet/$expand", params: { url: key_numbers, filter: "とうにょう" }

      expect(response).to have_http_status(:ok)
      expect(body).to include("resourceType" => "ValueSet", "url" => key_numbers)
      expect(body.dig("expansion", "contains")).to eq([])
    end

    it "$validate-code は result が false" do
      get "/fhir/r5/ValueSet/$validate-code", params: { url: key_numbers, system: key_number, code: "20050020" }

      expect(response).to have_http_status(:ok)
      expect(parameter("result")).to eq({ "name" => "result", "valueBoolean" => false })
      expect(parameter("message")["valueString"]).to match(/入っていない/)
    end
  end

  context "マスターを入れたとき" do
    before { load_masters }

    it "$lookup は Parameters で、名称・版・カナ・状態と、ほかの体系のコードを返す" do
      get "/fhir/r5/CodeSystem/$lookup", params: { system: key_number, code: "20071578" }

      expect(response).to have_http_status(:ok)
      expect(body["resourceType"]).to eq("Parameters")
      expect(parameter("display")).to eq({ "name" => "display", "valueString" => "糖尿病性腎症" })
      expect(parameter("version")).to eq({ "name" => "version", "valueString" => "2026-06-01" })
      expect(parameter("designation")["part"]).to include({ "name" => "value", "valueString" => "トウニョウビョウセイジンショウ" })
      properties = body["parameter"].select { _1["name"] == "property" }.map { |property| property["part"].to_h { [ _1["name"], _1.except("name").values.first ] } }
      expect(properties).to include(
        { "code" => "status", "value" => "active" },
        { "code" => "coding", "value" => { "system" => Terminology::Systems::DISEASE_RECEIPT, "code" => "2503005" } },
        { "code" => "icd10_1", "value" => { "system" => Terminology::Systems::ICD10, "code" => "E142" }, "basis" => "base_disease" },
        { "code" => "icd10_2", "value" => { "system" => Terminology::Systems::ICD10, "code" => "N083" }, "basis" => "base_disease" }
      )
    end

    it "$lookup で無いコードは 404、ICD-10 の体系は 400（扱わない）、system と code が無ければ 400" do
      get "/fhir/r5/CodeSystem/$lookup", params: { system: key_number, code: "99999998" }
      expect(response).to have_http_status(:not_found)

      get "/fhir/r5/CodeSystem/$lookup", params: { system: Terminology::Systems::ICD10, code: "E11" }
      expect(response).to have_http_status(:bad_request)
      expect(body.dig("issue", 0, "code")).to eq("not-supported")

      get "/fhir/r5/CodeSystem/$lookup", params: { code: "20050020" }
      expect(response).to have_http_status(:bad_request)
      expect(body.dig("issue", 0, "code")).to eq("required")
    end

    it "$expand は、ValueSet の expansion に候補を並べる。修飾語との組み合わせが必須の病名は property で示す" do
      get "/fhir/r5/ValueSet/$expand", params: { url: key_numbers, filter: "こっせつ", count: 5 }

      expect(response).to have_http_status(:ok)
      expect(body.dig("expansion", "contains")).to eq([
        { "system" => key_number, "code" => "20061949", "display" => "骨折",
          "property" => [ { "code" => "standaloneForbidden", "valueBoolean" => true } ] }
      ])
      expect(body.dig("expansion", "property")).to eq([ { "code" => "standaloneForbidden" } ])
      expect(body.dig("expansion", "parameter")).to include({ "name" => "filter", "valueString" => "こっせつ" }, { "name" => "count", "valueInteger" => 5 })
    end

    it "$expand で扱わない値集合は 400" do
      get "/fhir/r5/ValueSet/$expand", params: { url: Terminology::ValueSets::ICD10, filter: "E11" }

      expect(response).to have_http_status(:bad_request)
      expect(body.dig("issue", 0, "code")).to eq("not-supported")
    end

    it "$validate-code は、result・正しい名称・理由を返す" do
      get "/fhir/r5/ValueSet/$validate-code", params: { url: key_numbers, system: key_number, code: "20050020", display: "２型糖尿病" }
      expect(parameter("result")["valueBoolean"]).to be(true)
      expect(parameter("display")["valueString"]).to eq("２型糖尿病")

      get "/fhir/r5/ValueSet/$validate-code", params: { url: key_numbers, system: key_number, code: "20050020", display: "2型糖尿病" }
      expect(parameter("result")["valueBoolean"]).to be(false)
      expect(parameter("message")["valueString"]).to match(/名称が違う/)
    end
  end
end
