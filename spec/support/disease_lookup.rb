# 傷病名マスターの検索の欄（用語サービスの 4 段）の spec の補助
module DiseaseLookup
  VALUE_SET = "terminology:http://medis.or.jp/ValueSet/master-disease-keyNumber".freeze

  # 配られたマスターから抜き出した本物の行（skoba/anlage#322）
  def load_disease_master
    fixtures = Rails.root.join("spec/fixtures/terminology")
    Terminology::Loader.call(kind: "disease", version: "2026-06-01", path: fixtures.join("b_20260601_extract.txt"), retired_path: fixtures.join("hb_20260601_extract.txt"))
  end

  # 傷病名マスターを値集合に指した OPT はまだ無い（人間が作る）。OPT は書き換えず、登録した web_template の
  # 病名の欄だけを、その OPT を読んだときの形（ProblemList の at0002 の実測と同じキー）にする。届いたら置き換える
  def lookup_template(alternatives: %w[DV_TEXT DV_CODED_TEXT])
    template = Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/jp_problem_list.opt").read)
    field = template.fields.find { _1["name"] == "problem_diagnosis_at0002" }
    field.merge!("rm_type" => "DV_CODED_TEXT", "rm_type_alternatives" => alternatives, "code_list" => [], "value_set_uri" => VALUE_SET)
    field["input_kind"] = Opt::InputKind.for(field, alternatives)
    template.tap(&:save!)
  end
end

RSpec.configure { |config| config.include DiseaseLookup }
