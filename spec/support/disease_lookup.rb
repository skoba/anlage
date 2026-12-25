# 傷病名マスターの検索の欄（用語サービスの 4 段）の spec の補助
module DiseaseLookup
  # 配られたマスターから抜き出した本物の行（skoba/anlage#322）
  def load_disease_master
    fixtures = Rails.root.join("spec/fixtures/terminology")
    Terminology::Loader.call(kind: "disease", version: "2026-06-01", path: fixtures.join("b_20260601_extract.txt"), retired_path: fixtures.join("hb_20260601_extract.txt"))
  end

  # 病名登録の OPT（人間作。病名は、傷病名マスターを指す DV_CODED_TEXT と DV_TEXT の両方）
  def lookup_template
    Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/jp_problem_list.opt").read).tap(&:save!)
  end

  # コードが必須の形（DV_TEXT の代わりが無い）。OPT は書き換えず、登録した web_template の病名の欄の代わりの型だけを減らす
  def coded_only_template
    lookup_template.tap do |template|
      template.fields.find { _1["name"] == "problem_diagnosis_at0002" }["rm_type_alternatives"] = %w[DV_CODED_TEXT]
      template.save!
    end
  end
end

RSpec.configure { |config| config.include DiseaseLookup }
