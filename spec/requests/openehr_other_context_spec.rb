require "rails_helper"

# skoba/anlage#342（openehr-rails 0.17.0、openehr-rails#141）。`/openehr/v1` の commit の context の other_context を、
# 受けて保存し、書いたまま返す。0.16.0 では 422 で断っていた（#46）。Anlage の帳票は other_context を書かないので、
# これが効くのは REST（Postman など）で入れた記録だけ。
# 記録は ProblemList.opt（CKM 由来の実物）を committer で入れ、保存した記録の canonical JSON に、同じ OPT の other_context
# （ITEM_TREE at0006、名前は OPT の用語定義の「Tree」）を足して commit する。at0006 の中は CLUSTER のスロット（at0008、
# どの CLUSTER も入る）なので、jp_referral.opt にある CKM の CLUSTER.address.v1 の「City/Town」（at0002、DV_TEXT）を入れる。
RSpec.describe "other_context を持つ記録の commit（POST /openehr/v1/ehr/:ehr_id/composition）", type: :request do
  let(:template) { Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/ProblemList.opt").read).tap(&:save!) }
  let(:ehr) { OpenehrRails::Rm::Ehr.create!(ehr_id: SecureRandom.uuid) }
  let(:other_context) do
    {
      "_type" => "ITEM_TREE", "archetype_node_id" => "at0006", "name" => { "_type" => "DV_TEXT", "value" => "Tree" },
      "items" => [
        {
          "_type" => "CLUSTER", "archetype_node_id" => "openEHR-EHR-CLUSTER.address.v1", "name" => { "_type" => "DV_TEXT", "value" => "Address" },
          "items" => [
            { "_type" => "ELEMENT", "archetype_node_id" => "at0002", "name" => { "_type" => "DV_TEXT", "value" => "City/Town" },
              "value" => { "_type" => "DV_TEXT", "value" => "東京" } }
          ]
        }
      ]
    }
  end
  let(:composition) do
    uid = Opt::RmCompositionCommitter.call(template, { "problem_diagnosis_at0002" => "狭心症" }).uid
    OpenehrRails::Rm::Composition.latest.find_by!(uid: uid).to_canonical_hash.deep_stringify_keys.except("uid").tap do |hash|
      hash["context"]["other_context"] = other_context
    end
  end

  it "201 で受け、GET で other_context を書いたまま返す" do
    post "/openehr/v1/ehr/#{ehr.ehr_id}/composition", params: composition.to_json, headers: { "Content-Type" => "application/json" }

    expect(response).to have_http_status(:created), response.body
    location = response.headers["Location"]
    get location, headers: { "Accept" => "application/json" }

    expect(JSON.parse(response.body).dig("context", "other_context")).to eq(other_context)
  end

  it "AQL のパスで、other_context の中の値を引ける" do
    post "/openehr/v1/ehr/#{ehr.ehr_id}/composition", params: composition.to_json, headers: { "Content-Type" => "application/json" }

    rows = OpenehrRails::Aql::Executor.execute(<<~AQL).rows
      SELECT c/context/other_context[at0006]/items[openEHR-EHR-CLUSTER.address.v1]/items[at0002]/value/value
      FROM EHR e[ehr_id/value='#{ehr.ehr_id}'] CONTAINS COMPOSITION c
    AQL

    expect(rows).to eq([ [ "東京" ] ])
  end
end
