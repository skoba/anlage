# 1 号用紙の病名の記録（skoba/anlage#365）。OPT の帳票では書けない値（様式に無い転帰など）も見るため、canonical を直に組んで RM に commit する。
# 値は合成。アーキタイプ ID と at-code は実物（CKM の problem_diagnosis.v1、openehr-templates-jp の problem_diagnosis_outcome.v0 と applicable_coverage.v0）
module Form1Records
  PROBLEM = "openEHR-EHR-EVALUATION.problem_diagnosis.v1".freeze
  OUTCOME = "openEHR-EHR-CLUSTER.problem_diagnosis_outcome.v0".freeze
  COVERAGE = "openEHR-EHR-CLUSTER.applicable_coverage.v0".freeze
  SECTION = "openEHR-EHR-SECTION.problem_list.v0".freeze

  def commit_disease(ehr, name, started: nil, ended: nil, outcome: nil, certainty: nil, coverage: nil, coverage_name: nil, occupational: nil, uid: SecureRandom.uuid, template_id: "jp_problem_list")
    cluster_items = [ (rm_element("at0005", "診療開始日", rm_date(started)) if started), (rm_element("at0006", "診療終了日", rm_date(ended)) if ended),
                      (rm_element("at0001", "転帰", outcome.is_a?(Array) ? rm_coded(*outcome) : rm_text(outcome)) if outcome) ].compact
    items = [ rm_element("at0002", "プロブレム・診断名", rm_text(name)) ]
    items << rm_element("at0073", "診断確度", rm_coded(*certainty)) if certainty
    items << rm_root("CLUSTER", OUTCOME, "プロブレム・診断の転帰", "items" => cluster_items) if cluster_items.any?
    coverage_items = coverage_items(coverage, coverage_name, occupational)
    items << rm_root("CLUSTER", COVERAGE, "適用保険", "items" => coverage_items) if coverage_items.any?
    entry = rm_root("EVALUATION", PROBLEM, "プロブレム・診断",
                    "data" => { "_type" => "ITEM_TREE", "archetype_node_id" => "at0001", "name" => rm_text("structure"), "items" => items })
    canonical = rm_root("COMPOSITION", "openEHR-EHR-COMPOSITION.problem_list.v2", "jp_problem_list",
                        "content" => [ rm_root("SECTION", SECTION, "Problem list", "items" => [ entry ]) ])
    canonical["archetype_details"]["template_id"] = { "_type" => "TEMPLATE_ID", "value" => template_id }
    OpenehrRails::Rm::CompositionCommitter.commit(canonical, uid:, ehr:, owner: nil, context_start_time: "2026-12-25T09:00:00+09:00")
  end

  private

  def coverage_items(coverage, name, occupational)
    applied = { "_type" => "CLUSTER", "archetype_node_id" => "at0003", "name" => rm_text("適用する保険・公費"),
                "items" => [ rm_element("at0005", "名称", rm_text(name)) ] }
    [ (rm_element("at0002", "適用の区分", rm_coded(*coverage)) if coverage), (applied if name),
      (rm_element("at0009", "職務上の事由", rm_coded(*occupational)) if occupational) ].compact
  end

  def rm_text(value) = { "_type" => "DV_TEXT", "value" => value }
  def rm_date(value) = { "_type" => "DV_DATE_TIME", "value" => value }

  def rm_coded(code, label)
    { "_type" => "DV_CODED_TEXT", "value" => label,
      "defining_code" => { "_type" => "CODE_PHRASE", "terminology_id" => { "_type" => "TERMINOLOGY_ID", "value" => "local" }, "code_string" => code } }
  end

  def rm_element(node_id, name, value) = { "_type" => "ELEMENT", "archetype_node_id" => node_id, "name" => rm_text(name), "value" => value }

  def rm_root(type, archetype_id, name, attributes)
    { "_type" => type, "archetype_node_id" => archetype_id, "name" => rm_text(name),
      "archetype_details" => { "_type" => "ARCHETYPED", "archetype_id" => { "_type" => "ARCHETYPE_ID", "value" => archetype_id }, "rm_version" => "1.0.4" } }.merge(attributes)
  end
end

RSpec.configure { |config| config.include Form1Records, type: :request }
