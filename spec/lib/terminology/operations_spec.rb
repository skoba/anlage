require "rails_helper"

# 用語サービス 2 段: lookup・expand・validate_code（skoba/anlage#323、R-20261129-10、計画書 3.1 節・6 節）。
# 帳票・パスカード・FHIR の読み出しは、この 3 つだけを呼ぶ。fixture は配られたマスターから抜き出した本物の行（#322）
RSpec.describe Terminology do
  let(:fixtures) { Rails.root.join("spec/fixtures/terminology") }
  let(:systems) { Terminology::Systems }

  def load_masters
    Terminology::Loader.call(kind: "disease", version: "2026-06-01", path: fixtures.join("b_20260601_extract.txt"), retired_path: fixtures.join("hb_20260601_extract.txt"))
    Terminology::Loader.call(kind: "modifier", version: "2026-06-01", path: fixtures.join("z_20260601_extract.txt"))
  end

  context "マスターを入れていないとき" do
    it "lookup と validate_code は「入っていない」、expand は空" do
      expect(described_class.lookup(system: systems::DISEASE_KEY_NUMBER, code: "20050020")).to have_attributes(outcome: :not_loaded, found?: false)
      expect(described_class.validate_code(value_set: Terminology::ValueSets::DISEASE_KEY_NUMBER, system: systems::DISEASE_KEY_NUMBER, code: "20050020"))
        .to have_attributes(result: false, message: /入っていない/)
      expect(described_class.expand(value_set: Terminology::ValueSets::DISEASE_KEY_NUMBER, filter: "とうにょう")).to have_attributes(outcome: :not_loaded, contains: [])
    end
  end

  context "マスターを入れたとき" do
    before { load_masters }

    describe ".lookup" do
      it "病名管理番号で引くと、名称・カナと、傷病名コード・病名交換用コード・ICD-10 を属性として返す" do
        found = described_class.lookup(system: systems::DISEASE_KEY_NUMBER, code: "20071578")

        expect(found).to have_attributes(outcome: :found, display: "糖尿病性腎症", kana: "トウニョウビョウセイジンショウ", status: "active", version: "2026-06-01")
        expect(found.codings).to include(
          { system: systems::DISEASE_KEY_NUMBER, code: "20071578" },
          { system: systems::DISEASE_RECEIPT, code: "2503005" },
          { system: systems::DISEASE_EXCHANGE, code: "MEF5" }
        )
      end

      it "ICD-10 には、役割（基礎疾患・症状発現）と、もとの病名（修飾語の無い病名）の分類であるという印を付ける（G3）" do
        found = described_class.lookup(system: systems::DISEASE_RECEIPT, code: "2503005")

        expect(found.codings.select { _1[:system] == systems::ICD10 }).to contain_exactly(
          { system: systems::ICD10, code: "E142", role: "icd10_1", basis: "base_disease" },
          { system: systems::ICD10, code: "N083", role: "icd10_2", basis: "base_disease" }
        )
      end

      it "傷病名コード・病名交換用コードでも、同じ病名を引く" do
        expect(described_class.lookup(system: systems::DISEASE_RECEIPT, code: "2500015").display).to eq("２型糖尿病")
        expect(described_class.lookup(system: systems::DISEASE_EXCHANGE, code: "U23V").display).to eq("２型糖尿病")
      end

      it "廃止の病名は、状態「廃止」と、移行先（病名管理番号・名称）を返す" do
        retired = described_class.lookup(system: systems::DISEASE_RECEIPT, code: "3489034")

        expect(retired).to have_attributes(outcome: :found, status: "retired", display: "１＋１／２症候群")
        expect(retired.successor).to eq({ system: systems::DISEASE_KEY_NUMBER, code: "20079805", display: "一眼半水平注視麻痺症候群" })
      end

      it "修飾語も引ける。前置か後置かを、修飾語コードの範囲で返す" do
        expect(described_class.lookup(system: systems::MODIFIER_KEY_NUMBER, code: "27000358")).to have_attributes(display: "左", modifier_position: "prefix")
        expect(described_class.lookup(system: systems::MODIFIER_RECEIPT, code: "8002")).to have_attributes(display: "の疑い", modifier_position: "postfix")
      end

      it "無いコードは not_found。ICD-10 は病名の属性で、ICD-10 の名称は入っていないので not_supported" do
        expect(described_class.lookup(system: systems::DISEASE_KEY_NUMBER, code: "99999998")).to have_attributes(outcome: :not_found, found?: false)
        expect(described_class.lookup(system: systems::ICD10, code: "E11")).to have_attributes(outcome: :not_supported)
      end
    end

    describe ".expand" do
      let(:key_numbers) { Terminology::ValueSets::DISEASE_KEY_NUMBER }

      it "ひらがなの問いでも、カナ名称から引く。コードは値集合の体系（病名管理番号）で返す" do
        expanded = described_class.expand(value_set: key_numbers, filter: "とうにょう")

        expect(expanded.outcome).to eq(:found)
        expect(expanded.contains).to eq([
          { system: systems::DISEASE_KEY_NUMBER, code: "20071578", display: "糖尿病性腎症", standalone_forbidden: false },
          { system: systems::DISEASE_KEY_NUMBER, code: "20050020", display: "２型糖尿病", standalone_forbidden: false }
        ])
      end

      it "前方一致を先に、部分一致をあとに並べる（全角・半角をそろえる）" do
        expect(described_class.expand(value_set: key_numbers, filter: "2").contains.map { _1[:display] }).to eq(%w[２型糖尿病])
        expect(described_class.expand(value_set: key_numbers, filter: "糖尿病").contains.map { _1[:display] }).to eq(%w[糖尿病性腎症 ２型糖尿病])
      end

      it "修飾語との組み合わせが必須の病名には印を付ける" do
        expect(described_class.expand(value_set: key_numbers, filter: "こっせつ").contains).to eq([
          { system: systems::DISEASE_KEY_NUMBER, code: "20061949", display: "骨折", standalone_forbidden: true }
        ])
      end

      it "廃止の病名は既定で出さない" do
        expect(described_class.expand(value_set: Terminology::ValueSets::DISEASE_RECEIPT, filter: "症候群").contains.map { _1[:code] }).to eq(%w[8830496])
      end

      it "件数で切る。% と _ は文字として扱う" do
        expect(described_class.expand(value_set: key_numbers, filter: "", count: 2).contains.size).to eq(2)
        expect(described_class.expand(value_set: key_numbers, filter: "%").contains).to eq([])
      end

      it "修飾語の値集合も引ける" do
        expect(described_class.expand(value_set: Terminology::ValueSets::MODIFIER_KEY_NUMBER, filter: "ひだり").contains.map { _1[:display] }).to eq(%w[左])
      end

      it "知らない値集合と ICD-10 の値集合は not_supported" do
        expect(described_class.expand(value_set: "http://example.org/ValueSet/x", filter: "a")).to have_attributes(outcome: :not_supported, contains: [])
        expect(described_class.expand(value_set: Terminology::ValueSets::ICD10, filter: "E11")).to have_attributes(outcome: :not_supported)
      end
    end

    describe ".validate_code" do
      let(:key_numbers) { Terminology::ValueSets::DISEASE_KEY_NUMBER }

      it "値集合にある、使える病名のコードは正しい。正しい名称を返す" do
        expect(described_class.validate_code(value_set: key_numbers, system: systems::DISEASE_KEY_NUMBER, code: "20050020", display: "２型糖尿病"))
          .to have_attributes(result: true, display: "２型糖尿病")
      end

      it "名称が違えば正しくない。理由と正しい名称を返す" do
        expect(described_class.validate_code(value_set: key_numbers, system: systems::DISEASE_KEY_NUMBER, code: "20050020", display: "2型糖尿病"))
          .to have_attributes(result: false, display: "２型糖尿病", message: /名称が違う/)
      end

      it "体系が値集合と違う、コードが無い、廃止の病名は、正しくない" do
        expect(described_class.validate_code(value_set: key_numbers, system: systems::DISEASE_RECEIPT, code: "2500015")).to have_attributes(result: false, message: /体系/)
        expect(described_class.validate_code(value_set: key_numbers, system: systems::DISEASE_KEY_NUMBER, code: "99999998")).to have_attributes(result: false, message: /無い/)
        expect(described_class.validate_code(value_set: Terminology::ValueSets::DISEASE_RECEIPT, system: systems::DISEASE_RECEIPT, code: "3489034"))
          .to have_attributes(result: false, message: /廃止.*一眼半水平注視麻痺症候群/)
      end
    end
  end
end
