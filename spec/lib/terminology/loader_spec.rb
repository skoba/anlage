require "rails_helper"

# 用語サービス 1 段: 表とローダー（skoba/anlage#322、R-20261129-10、計画書 docs/design/terminology-service-plan.md 4 節）。
# fixture は、診療報酬情報提供サービスが配る傷病名マスター・旧傷病名管理ファイル・修飾語マスター（令和 8 年 6 月 1 日の配布）から
# 抜き出した本物の行（出どころは各ファイルの先頭のコメント）。記録に残すコードの軸は病名管理番号（R-20261129-10）。
RSpec.describe Terminology::Loader do
  let(:fixtures) { Rails.root.join("spec/fixtures/terminology") }
  let(:disease_file) { fixtures.join("b_20260601_extract.txt") }
  let(:retired_file) { fixtures.join("hb_20260601_extract.txt") }
  let(:modifier_file) { fixtures.join("z_20260601_extract.txt") }

  def load_disease(**options)
    described_class.call(kind: "disease", version: "2026-06-01", path: disease_file, retired_path: retired_file, **options)
  end

  def concept_by(system, code)
    Terminology::Concept.joins(:codings).find_by!(terminology_concept_codings: { system: system, code: code })
  end

  describe "傷病名マスター" do
    before { load_disease }

    it "病名管理番号を軸に、傷病名コード・病名交換用コード・ICD-10 のどれからでも同じ病名に行き着く" do
      by_key = concept_by(Terminology::Systems::DISEASE_KEY_NUMBER, "20050020")

      expect(by_key).to have_attributes(kind: "disease", key_number: "20050020", display: "２型糖尿病", kana: "２ガタトウニョウビョウ", status: "active")
      expect(concept_by(Terminology::Systems::DISEASE_RECEIPT, "2500015")).to eq(by_key)
      expect(concept_by(Terminology::Systems::DISEASE_EXCHANGE, "U23V")).to eq(by_key)
      expect(Terminology::Concept.joins(:codings).where(terminology_concept_codings: { system: Terminology::Systems::ICD10, code: "E11" })).to include(by_key)
    end

    it "ICD-10 は、基礎疾患（ICD-10-1）と症状発現（ICD-10-2）の 2 つの組を、役割つきで持つ" do
      nephropathy = concept_by(Terminology::Systems::DISEASE_KEY_NUMBER, "20071578")

      expect(nephropathy.codings.where(system: Terminology::Systems::ICD10).pluck(:role, :code)).to contain_exactly([ "icd10_1", "E142" ], [ "icd10_2", "N083" ])
    end

    it "修飾語との組み合わせが必須の病名（単独使用禁止区分 01）に印を持つ" do
      expect(concept_by(Terminology::Systems::DISEASE_RECEIPT, "8290015")).to have_attributes(display: "骨折", standalone_forbidden: true)
      expect(concept_by(Terminology::Systems::DISEASE_RECEIPT, "2500015")).to have_attributes(standalone_forbidden: false)
    end

    it "名称とコードは書き換えず、検索用にそろえた文字は別の列に持つ" do
      concept = concept_by(Terminology::Systems::DISEASE_RECEIPT, "2500015")

      expect(concept.raw[5]).to eq(concept.display)
      expect(concept.search_text).to include("2型糖尿病").and include("2ガタトウニョウビョウ")
    end

    it "旧傷病名管理ファイルの病名は、状態「廃止」で入り、移行先の病名をたどれる（病名管理番号は無く、傷病名コードで引く）" do
      retired = concept_by(Terminology::Systems::DISEASE_RECEIPT, "3489034")

      expect(retired).to have_attributes(status: "retired", key_number: nil, abolished_on: Date.new(2003, 5, 31),
                                         successor_receipt_code: "8830496", successor_key_number: "20079805")
      expect(retired.successor).to eq(concept_by(Terminology::Systems::DISEASE_KEY_NUMBER, "20079805"))
      expect(concept_by(Terminology::Systems::DISEASE_RECEIPT, "7450008").successor).to be_nil
    end

    it "版と、取り込んだファイルの指紋を残す" do
      code_system = Terminology::CodeSystem.find_by!(kind: "disease")

      expect(code_system.version).to eq("2026-06-01")
      expect(code_system.source_files.map { _1["name"] }).to eq(%w[b_20260601_extract.txt hb_20260601_extract.txt])
      expect(code_system.source_files.first["sha256"]).to eq(Digest::SHA256.file(disease_file).hexdigest)
      expect(code_system.concepts.count).to eq(9)
    end
  end

  describe "修飾語マスター" do
    it "修飾語コード・修飾語管理番号・修飾語交換用コードのどれからでも引ける" do
      described_class.call(kind: "modifier", version: "2026-06-01", path: modifier_file)
      left = concept_by(Terminology::Systems::MODIFIER_RECEIPT, "2049")

      expect(left).to have_attributes(kind: "modifier", key_number: "27000358", display: "左", kana: "ヒダリ", status: "active")
      expect(concept_by(Terminology::Systems::MODIFIER_KEY_NUMBER, "27000358")).to eq(left)
      expect(concept_by(Terminology::Systems::MODIFIER_EXCHANGE, "5186")).to eq(left)
    end
  end

  describe "入れ直しと、合わないファイル" do
    it "同じ種類の版を入れ直すと、1 つのトランザクションで前の版と入れ替わる" do
      load_disease
      load_disease(version: "2026-12-01")

      expect(Terminology::CodeSystem.where(kind: "disease").pluck(:version)).to eq(%w[2026-12-01])
      expect(Terminology::Concept.where(kind: "disease").count).to eq(9)
    end

    it "マスター種別と項目の数が種類に合わないファイルは、何も入れずに止まる（前の版は残る）" do
      load_disease

      expect { described_class.call(kind: "disease", version: "2026-12-01", path: modifier_file) }
        .to raise_error(Terminology::Loader::FormatError, /z_20260601_extract\.txt.*行 5.*マスター種別/)
      expect(Terminology::CodeSystem.find_by!(kind: "disease").version).to eq("2026-06-01")
      expect(Terminology::Concept.count).to eq(9)
    end
  end
end
