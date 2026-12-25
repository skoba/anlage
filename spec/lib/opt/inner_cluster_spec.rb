require "rails_helper"

# skoba/anlage#365: 埋め込みルートの中の、アーキタイプの根でない CLUSTER（適用保険の「適用する保険・公費」at0003）。
# この形を含む OPT はまだ手元に無いので、ProblemList.opt の web_template に、実物の ADL（openehr-templates-jp `e070c07` の
# openEHR-EHR-CLUSTER.applicable_coverage.v0.adl）の ID と at-code で field を足して確かめる（合成）
RSpec.describe "埋め込みルートの中の CLUSTER（#365）" do
  coverage = "openEHR-EHR-CLUSTER.applicable_coverage.v0"
  tree = "/content[openEHR-EHR-EVALUATION.problem_diagnosis.v1]/data[at0001]/items[#{coverage}]"

  let(:template) do
    Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/ProblemList.opt").read).tap do |template|
      common = { "rm_type" => "DV_TEXT", "input_kind" => "text", "archetype_id" => coverage, "root_label" => "適用保険", "containers" => [],
                 "root_chain" => [ { "archetype_id" => coverage, "index" => 0, "label" => "適用保険" } ] }
      template.entries.sole["fields"].push(
        common.merge("name" => "coverage_name", "label" => "名称", "node_id" => "at0005", "path" => "#{tree}/items[at0003]/items[at0005]/value",
                     "inner_clusters" => { "at0003" => "適用する保険・公費" }),
        common.merge("name" => "coverage_comment", "label" => "コメント", "node_id" => "at0010", "path" => "#{tree}/items[at0010]/value")
      )
    end
  end
  let(:values) { { "problem_diagnosis_at0002" => "高血圧症", "coverage_name" => "協会けんぽ", "coverage_comment" => "確認済み" } }
  let(:canonical) { JSON.parse(OpenEHR::Serializer::RMJSONSerializer.new(Opt::CompositionBuilder.new(template, values).build).serialize) }

  it "builder: ルートの CLUSTER の中に、at-code と名前を持つ CLUSTER を組む。archetype_details は付けない" do
    root = canonical.dig("content", 0, "data", "items").find { _1["archetype_node_id"] == coverage }
    inner, comment = root["items"]

    expect(root["archetype_details"]).to be_present
    expect(inner.values_at("_type", "archetype_node_id")).to eq(%w[CLUSTER at0003])
    expect(inner.dig("name", "value")).to eq("適用する保険・公費")
    expect(inner["archetype_details"]).to be_nil
    expect(inner["items"].map { [ _1["archetype_node_id"], _1.dig("value", "value") ] }).to eq([ %w[at0005 協会けんぽ] ])
    expect(comment["archetype_node_id"]).to eq("at0010")
  end

  it "reader: 読み戻せて、修正できる" do
    expect(Opt::CompositionReader.call(template, JSON.generate(canonical))).to eq(values)
    expect(Opt::CompositionEditability.editable?(template, canonical)).to be(true)
  end

  it "帳票の並び: CLUSTER の名前の枠に入れる" do
    entry = Opt::FormLayout.call(template).sole
    root = entry.items.last

    expect(root.label).to eq("適用保険")
    expect(root.items.first.label).to eq("適用する保険・公費")
    expect(root.items.first.items.map { _1["label"] }).to eq([ "名称" ])
    expect(root.items.last["label"]).to eq("コメント")
  end
end
