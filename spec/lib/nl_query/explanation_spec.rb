require "rails_helper"
require "support/nl_query_cards"

# 何をどう引いたかの説明（docs/design/s4-nl-aql-plan.md 1 節の 7）。選択とカードの文言と、組んだ AQL から、決まった形で組む。
# LLM には書かせない。実行の結果（記録の中身）は入力に無いので、説明にも現れない。
# 引く範囲（アーキタイプと版）は、組んだ AQL の FROM から取る。テンプレートは、選んだ項目の出どころとして書く（skoba/anlage#313）。
RSpec.describe NlQuery::Explanation do
  include_context "nl_query のカード"

  # 画面と同じく、選択から AQL を組み（実行はしない）、その AQL を説明に渡す
  def explain(**selection)
    selection = { conditions: [], template_id: false, across_versions: false }.merge(selection)
    run = QueryBuilder::Runner.call(**selection.slice(:columns, :conditions, :template_id, :across_versions, :order, :templates),
                                    execute: false, corpus: corpus)
    raise run.error if run.error

    described_class.build(selection, queries: run.queries, corpus: corpus)
  end

  def register(fixture_name)
    template = Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/#{fixture_name}.opt").read)
    template.pathcards = Opt::PathcardExtractor.call(template).cards
    template.save!
  end

  it "表示する項目、条件、引く範囲、項目の出どころを書く。値集合の条件は、表示名とコードの両方（a002）" do
    text = explain(columns: [ diagnosis ], conditions: [ { card: certainty, operator: "MATCHES", value: [ "at0074" ] } ])

    expect(text).to eq(
      "「プロブレム・診断」の「プロブレム・診断名」を表示します。" \
      "条件: 「診断確度」が 疑い（at0074）。" \
      "引く範囲: アーキタイプ openEHR-EHR-EVALUATION.problem_diagnosis.v1 を使った記録を、テンプレートを問わずに引きます。" \
      "この項目の出どころ: テンプレート ProblemList。"
    )
  end

  it "条件が無いとき、条件の文を書かない" do
    expect(explain(columns: [ systolic, diastolic ])).to eq(
      "「血圧」の「収縮期」「拡張期」を表示します。" \
      "引く範囲: アーキタイプ openEHR-EHR-OBSERVATION.blood_pressure.v2 を使った記録を、テンプレートを問わずに引きます。" \
      "この項目の出どころ: テンプレート CardiologyEncounter。"
    )
  end

  it "数値の条件は、値と単位と、演算子の言葉で書く" do
    {
      ">=" => "「収縮期」が 140 mm[Hg] 以上", ">" => "「収縮期」が 140 mm[Hg] より大きい", "<" => "「収縮期」が 140 mm[Hg] 未満",
      "<=" => "「収縮期」が 140 mm[Hg] 以下", "=" => "「収縮期」が 140 mm[Hg] に等しい"
    }.each do |operator, phrase|
      expect(explain(columns: [ systolic ], conditions: [ { card: systolic, operator: operator, value: 140 } ])).to include("条件: #{phrase}。")
    end
  end

  it "範囲の外、日時の範囲、文字列の一致・含む・いずれか、未記入を含む" do
    text = explain(columns: [ diagnosis ], conditions: [
      { card: onset, operator: "BETWEEN", value: { from: "2025-01-01", to: "2026-01-01" } },
      { card: diagnosis, operator: "MATCHES", value: [ "2型糖尿病", "高血圧症" ] },
      { card: diagnosis, operator: "CONTAINS", value: "糖尿病" },
      { card: diagnosis, operator: "=", value: "狭心症" },
      { card: certainty, operator: "MATCHES", value: [ "at0074", "at0075" ], include_missing: true }
    ])

    expect(text).to include(
      "条件: 「発症日時」が 2025-01-01 以降、2026-01-01 より前、かつ、" \
      "「プロブレム・診断名」が「2型糖尿病」「高血圧症」のいずれか、かつ、" \
      "「プロブレム・診断名」が「糖尿病」を含む、かつ、" \
      "「プロブレム・診断名」が「狭心症」に一致、かつ、" \
      "「診断確度」が 疑い（at0074）、推定（at0075）のいずれか（未記入を含む）。"
    )
    expect(explain(columns: [ systolic ], conditions: [ { card: systolic, operator: "OUTSIDE", value: { low: 100, high: 140 } } ]))
      .to include("条件: 「収縮期」が 100 mm[Hg] より低い、または 140 mm[Hg] より高い。")
    expect(explain(columns: [ diagnosis ], conditions: [ { card: onset, operator: "BETWEEN", value: { from: "2025-01-01" } } ]))
      .to include("条件: 「発症日時」が 2025-01-01 以降。")
  end

  it "画面から来た、片方が空の日時の範囲（from や to が空の文字）は、ある側だけを書く" do
    expect(explain(columns: [ diagnosis ], conditions: [ { card: onset, operator: "BETWEEN", value: { from: "", to: "2026-01-01" } } ]))
      .to include("条件: 「発症日時」が 2026-01-01 より前。")
  end

  it "どちらかを満たすは、「または」でつなぎ、括弧でくくる" do
    text = explain(columns: [ systolic ], conditions: [
      { any: [ { card: systolic, operator: ">=", value: 140 }, { card: diastolic, operator: ">=", value: 90 } ] }
    ])

    expect(text).to include("条件: （「収縮期」が 140 mm[Hg] 以上、または、「拡張期」が 90 mm[Hg] 以上）。")
  end

  it "テンプレートも表示する、を書く" do
    expect(explain(columns: [ diagnosis ], template_id: true)).to include("記録のテンプレートも表示します。")
  end

  # docs/reports/s4-explanation-check.md 3.2: 説明の「テンプレート: ProblemList」が、引く範囲と読めた（結果には jp_referral の行も入る）
  it "テンプレートは、選んだ項目の出どころとして書く。引く範囲は、テンプレートで絞っていないことを書く" do
    text = explain(columns: [ diagnosis, onset ], template_id: true,
                   conditions: [ { card: onset, operator: "BETWEEN", value: { from: "2025-01-01", to: "2026-01-01" } } ])

    expect(text).to end_with(
      "引く範囲: アーキタイプ openEHR-EHR-EVALUATION.problem_diagnosis.v1 を使った記録を、テンプレートを問わずに引きます。" \
      "この項目の出どころ: テンプレート ProblemList。"
    )
    expect(text).not_to include("。テンプレート: ")
  end

  # docs/reports/s4-explanation-check.md 3.3: 版をまたぐとき、説明に v2 が出なかった
  it "版をまたいで引くとき、実際に引く版を、組んだ AQL からすべて並べる" do
    register("patient_blood_pressure")
    v1_systolic = card("patient_blood_pressure.v1", "openEHR-EHR-OBSERVATION.blood_pressure.v1", "at0004")

    text = explain(columns: [ v1_systolic ], across_versions: true, conditions: [ { card: v1_systolic, operator: ">=", value: 140 } ])

    expect(text).to end_with(
      "アーキタイプの版をまたいで引きます。" \
      "引く範囲: アーキタイプ openEHR-EHR-OBSERVATION.blood_pressure.v1、openEHR-EHR-OBSERVATION.blood_pressure.v2 を使った記録を、" \
      "テンプレートを問わずに引きます。" \
      "同じ項目とされているもの: 「Systolic」と「収縮期」（CardiologyEncounter、blood_pressure.v2）。" \
      "この項目の出どころ: テンプレート patient_blood_pressure.v1。"
    )
  end

  # docs/reports/s4-explanation-check.md 7.2 の案 3b（skoba/anlage#317）。版の対応の表（config/version_mappings.yml）とカードから組む
  describe "版の対応の表で同じとされている、ほかの版の項目" do
    before { register("patient_blood_pressure") }

    let(:v1_systolic) { card("patient_blood_pressure.v1", "openEHR-EHR-OBSERVATION.blood_pressure.v1", "at0004") }
    let(:v1_diastolic) { card("patient_blood_pressure.v1", "openEHR-EHR-OBSERVATION.blood_pressure.v1", "at0005") }

    it "選んだ項目が 2 つのとき、項目ごとに並べる。同じ項目は 1 回だけ（表示と条件の両方にあっても）" do
      text = explain(columns: [ systolic, diastolic ], across_versions: true, conditions: [ { card: systolic, operator: ">=", value: 140 } ])

      expect(text).to include(
        "同じ項目とされているもの: 「収縮期」と「Systolic」（patient_blood_pressure.v1、blood_pressure.v1）、" \
        "「拡張期」と「Diastolic」（patient_blood_pressure.v1、blood_pressure.v1）。"
      )
    end

    it "版をまたいで引かないときは、出さない（並べると、その版も引くように読める）" do
      expect(explain(columns: [ v1_systolic ])).not_to include("同じ項目とされているもの")
    end

    it "版の対応の無い項目では、何も足さない" do
      queries = [ QueryBuilder::Runner::Query.new(aql: "FROM EHR e CONTAINS COMPOSITION c CONTAINS OBSERVATION o[openEHR-EHR-OBSERVATION.blood_pressure.v1]") ]
      text = described_class.build({ columns: [ v1_systolic ], conditions: [], across_versions: true }, queries: queries,
                                   mappings: QueryBuilder::VersionMappings.none, corpus: corpus)

      expect(text).not_to include("同じ項目とされているもの")
    end

    it "組んだ AQL が引かない版の項目は、並べない" do
      queries = [ QueryBuilder::Runner::Query.new(aql: "FROM EHR e CONTAINS COMPOSITION c CONTAINS OBSERVATION o[openEHR-EHR-OBSERVATION.blood_pressure.v1]") ]
      text = described_class.build({ columns: [ v1_systolic ], conditions: [], across_versions: true }, queries: queries, corpus: corpus)

      expect(text).not_to include("同じ項目とされているもの")
    end
  end

  # docs/design/s2-template-filter-plan.md 4.3（skoba/anlage#330）
  it "テンプレートで絞ったとき、引く範囲は「…のうち、テンプレート … の記録だけを引きます」。項目の出どころの文は、そのまま" do
    register("jp_referral")

    expect(explain(columns: [ diagnosis ], templates: [ "jp_referral" ])).to end_with(
      "引く範囲: アーキタイプ openEHR-EHR-EVALUATION.problem_diagnosis.v1 を使った記録のうち、テンプレート jp_referral の記録だけを引きます。" \
      "この項目の出どころ: テンプレート ProblemList。"
    )
    expect(explain(columns: [ diagnosis ], templates: %w[ProblemList jp_referral]))
      .to include("を使った記録のうち、テンプレート ProblemList、jp_referral の記録だけを引きます。")
    expect(explain(columns: [ diagnosis ], templates: [])).to include("を使った記録を、テンプレートを問わずに引きます。")
  end

  it "引く範囲のアーキタイプは、選んだカードからではなく、渡された AQL から取る" do
    queries = [ QueryBuilder::Runner::Query.new(aql: "SELECT o/data[at0001]/events[at0006]/data[at0003]/items[at0004]/value/magnitude\n" \
                                                     "FROM EHR e CONTAINS COMPOSITION c CONTAINS OBSERVATION o[openEHR-EHR-OBSERVATION.blood_pressure.v1]") ]

    text = described_class.build({ columns: [ systolic ], conditions: [] }, queries: queries)
    expect(text).to include("引く範囲: アーキタイプ openEHR-EHR-OBSERVATION.blood_pressure.v1 を使った記録を、")
  end

  it "同じ項目が 2 つのテンプレートにあるとき、出どころのテンプレートを並べる" do
    register("jp_referral")
    other = card("jp_referral", "openEHR-EHR-EVALUATION.problem_diagnosis.v1", "at0073")

    text = explain(columns: [ diagnosis ], conditions: [ { card: other, operator: "MATCHES", value: [ "at0074" ] } ])
    expect(text).to end_with("この項目の出どころ: テンプレート ProblemList、jp_referral。")
  end

  it "並べ替えを書く（skoba/anlage#242）" do
    expect(explain(columns: [ systolic ], order: { card: diastolic, direction: "desc" })).to include("「拡張期」の降順に並べます。")
    expect(explain(columns: [ systolic ], order: { card: systolic, direction: "asc" })).to include("「収縮期」の昇順に並べます。")
  end
end
