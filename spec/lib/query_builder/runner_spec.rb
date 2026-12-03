require "rails_helper"

# 組む → リンタ → 実行（docs/design/s2-query-builder-plan.md 6.3）。データは demo_initial（rake demo:reset の初期状態）。
# 期待する行は、評価 v2 のゴールド（spec/fixtures/evaluation/v2/aql.yml、臨床レビュー済み）の a001〜a005 の期待行と同じ。
RSpec.describe QueryBuilder::Runner do
  QB_BP_O = "openEHR-EHR-OBSERVATION.blood_pressure.v2".freeze
  QB_PD_E = "openEHR-EHR-EVALUATION.problem_diagnosis.v1".freeze
  QB_ANALYTE_C = "openEHR-EHR-CLUSTER.laboratory_test_analyte.v1".freeze
  QB_HEIGHT_O = "openEHR-EHR-OBSERVATION.height.v2".freeze

  before { Evaluation::Datasets.build("demo_initial") }

  let(:corpus) { QueryBuilder::Corpus.active }
  let(:gold) { Evaluation::Questions.from_v2.index_by(&:id) }

  def card(archetype_id, at_code)
    corpus.cards.find { |candidate| candidate["identity"].values_at("archetype_id", "at_code") == [ archetype_id, at_code ] } ||
      raise("カードが無い: #{archetype_id} #{at_code}")
  end

  def rows(run)
    run.rows.map { |row| row.map { |value| value.is_a?(Numeric) ? value.to_f : value } }
  end

  it "a001〜a005 と同じ選択を組んで実行すると、ゴールドの期待行と同じ行を返す（リンタの error なし）" do
    selections = {
      "a001" => { columns: [ card(QB_BP_O, "at0004") ], conditions: [ { card: card(QB_BP_O, "at0004"), operator: ">=", value: "140" } ] },
      "a002" => { columns: [ card(QB_PD_E, "at0002") ], conditions: [ { card: card(QB_PD_E, "at0073"), operator: "MATCHES", value: [ "at0074" ] } ] },
      "a003" => { columns: [ card(QB_PD_E, "at0002") ], template_id: true,
                  conditions: [ { card: card(QB_PD_E, "at0002"), operator: "MATCHES", value: [ "2型糖尿病", "高血圧症" ] } ] },
      "a004" => { columns: [ card(QB_ANALYTE_C, "at0001") ], conditions: [ { card: card(QB_ANALYTE_C, "at0024"), operator: "=", value: "空腹時血糖" } ] },
      "a005" => { columns: [ card(QB_HEIGHT_O, "at0004") ], conditions: [ { card: card(QB_HEIGHT_O, "at0004"), operator: ">=", value: "170" } ] }
    }

    selections.each do |id, selection|
      run = described_class.call(**selection)

      expect(run).to have_attributes(executed?: true, error: nil), "#{id}: #{run.error}\n#{run.aql}"
      expect(run.lint.findings.select(&:error?)).to be_empty
      expect(rows(run)).to match_array(gold.fetch(id).expected_rows), id
      expect(Evaluation::AqlScorer.score(gold.fetch(id), aql: run.aql).status).to eq(:match), id
    end
  end

  it "組めない選択は実行せず、理由を error に持つ（AQL は無い）" do
    run = described_class.call(columns: [])

    expect(run).to have_attributes(executed?: false, aql: nil, rows: [])
    expect(run.error).to include("表示する項目")
  end

  it "リンタの error がある AQL は実行しない（索引から消えたアーキタイプのカード）" do
    stale = card(QB_BP_O, "at0004")
    Template.where(template_id: "CardiologyEncounter").destroy_all

    run = described_class.call(columns: [ stale ])

    expect(run).to have_attributes(executed?: false, rows: [])
    expect(run.aql).to include(QB_BP_O)
    expect(run.lint.findings.select(&:error?).map(&:code)).to eq([ :path ])
  end

  it "execute: false なら、組んでリンタを通すところまで（プレビュー）" do
    run = described_class.call(columns: [ card(QB_BP_O, "at0004") ], execute: false)

    expect(run).to have_attributes(executed?: false, error: nil, rows: [])
    expect(run.lint.ok?).to be(true)
    expect(run.aql).to start_with("SELECT o/data[at0001]")
  end
  # docs/design/s2-query-builder-plan.md 7 節（R-20261125-6）。demo_initial（docs/design/sample-data-plan.md 3 節）の傷病は 15 件
  # （確定 9、疑い 3、推定 1、確度の記載なしの紹介状 2）、血圧 v2 は 11 件。値集合のコードは at0074＝疑い、at0076＝確定
  describe "未記入を含む、範囲の外、どちらかを満たす" do
    def run(**selection)
      described_class.call(**selection).tap do |result|
        expect(result).to have_attributes(executed?: true, error: nil), "#{result.error}\n#{result.aql}"
        expect(result.lint.findings.select(&:error?)).to be_empty
      end
    end

    it "未記入を含む: 「確定」だけでは 9 行、未記入を含めると確度の記載が無い紹介状の 1 行が足される。「疑い」（7 行。血液内科への紹介状 3 通を含む）に未記入を含めると 8 行" do
      diagnosis = card(QB_PD_E, "at0002")
      certainty = card(QB_PD_E, "at0073")

      confirmed = [ [ "2型糖尿病" ], [ "糖尿病性腎症" ], [ "高血圧症" ], [ "高血圧症" ], [ "鉄欠乏性貧血" ], [ "脂質異常症" ],
                    [ "慢性腎臓病" ], [ "2型糖尿病" ], [ "花粉症" ] ]
      unwritten = [ [ "2型糖尿病" ] ] # DEMO-01 の紹介状。DEMO-05 の紹介状の狭心症は「疑い」（R-20261126-5）

      expect(rows(run(columns: [ diagnosis ], conditions: [ { card: certainty, operator: "MATCHES", value: [ "at0076" ] } ])))
        .to match_array(confirmed)
      expect(rows(run(columns: [ diagnosis ], conditions: [ { card: certainty, operator: "MATCHES", value: [ "at0076" ], include_missing: true } ])))
        .to match_array(confirmed + unwritten)
      expect(rows(run(columns: [ diagnosis ], conditions: [ { card: certainty, operator: "MATCHES", value: [ "at0074" ], include_missing: true } ])))
        .to match_array([ [ "高血圧症" ], [ "起立性低血圧" ], [ "狭心症" ], [ "狭心症" ], [ "白血病" ], [ "悪性リンパ腫" ], [ "多発性骨髄腫" ] ] + unwritten)
    end

    it "範囲の外: 収縮期が 100〜110 の外は 10 行（104 だけが中）、90〜140 の外は 3 行（低い 88、高い 148・152）" do
      systolic = card(QB_BP_O, "at0004")

      expect(rows(run(columns: [ systolic ], conditions: [ { card: systolic, operator: "OUTSIDE", value: { low: 100, high: 110 } } ])))
        .to match_array([ [ 148.0 ], [ 152.0 ], [ 138.0 ], [ 134.0 ], [ 88.0 ], [ 96.0 ], [ 132.0 ], [ 128.0 ], [ 126.0 ], [ 118.0 ] ])
      expect(rows(run(columns: [ systolic ], conditions: [ { card: systolic, operator: "OUTSIDE", value: { low: 90, high: 140 } } ]))).to match_array([ [ 148.0 ], [ 152.0 ], [ 88.0 ] ])
    end

    it "どちらかを満たす: 収縮期 >= 140 または拡張期 >= 80 は 7 行、拡張期 >= 90 にすると 4 行（拡張期だけ高い 132／94・128／92 を含む）。ほかの条件とは AND" do
      systolic = card(QB_BP_O, "at0004")
      diastolic = card(QB_BP_O, "at0005")
      either = ->(low) { { any: [ { card: systolic, operator: ">=", value: "140" }, { card: diastolic, operator: ">=", value: low } ] } }

      expect(rows(run(columns: [ systolic, diastolic ], conditions: [ either.call("80") ])))
        .to match_array([ [ 148.0, 86.0 ], [ 152.0, 92.0 ], [ 138.0, 84.0 ], [ 134.0, 82.0 ], [ 132.0, 94.0 ], [ 128.0, 92.0 ], [ 126.0, 88.0 ] ])
      expect(rows(run(columns: [ systolic, diastolic ], conditions: [ either.call("90") ])))
        .to match_array([ [ 148.0, 86.0 ], [ 152.0, 92.0 ], [ 132.0, 94.0 ], [ 128.0, 92.0 ] ])
      expect(rows(run(columns: [ systolic, diastolic ], conditions: [ either.call("80"), { card: systolic, operator: ">", value: "200" } ]))).to eq([])
    end
  end

  # 並べ替え（docs/design/s4-nl-aql-plan.md 13 節。skoba/anlage#242）。行の順を見る
  describe "並べ替え" do
    let(:systolic) { card(QB_BP_O, "at0004") }
    let(:diastolic) { card(QB_BP_O, "at0005") }

    it "数値の昇順と降順: 収縮期 >= 130 の 5 行が、値の順に並ぶ" do
      condition = { card: systolic, operator: ">=", value: 130 }
      ascending = described_class.call(columns: [ systolic ], conditions: [ condition ], order: { card: systolic, direction: :asc })
      descending = described_class.call(columns: [ systolic ], conditions: [ condition ], order: { card: systolic, direction: :desc })

      expect(ascending.lint).to be_ok
      expect(ascending.rows.flatten).to eq([ 132.0, 134.0, 138.0, 148.0, 152.0 ])
      expect(descending.rows.flatten).to eq([ 152.0, 148.0, 138.0, 134.0, 132.0 ])
      expect(ascending.aql.lines.last).to end_with("/items[at0004]/value/magnitude ASC")
    end

    it "表示しない項目（拡張期）で並べる" do
      run = described_class.call(columns: [ systolic, diastolic ], conditions: [ { card: systolic, operator: ">=", value: 130 } ],
                                 order: { card: diastolic, direction: :desc })

      expect(run.rows.map(&:last)).to eq(run.rows.map(&:last).sort.reverse)
      expect(run.rows.size).to eq(5)
    end

    it "版をまたいで引くときは、並べ替えを組まない（版ごとの AQL の行をつなぐので、全体の順にならない）。理由を error に持つ" do
      run = described_class.call(columns: [ systolic ], order: { card: systolic, direction: :asc }, across_versions: true)

      expect(run).not_to be_executed
      expect(run.error).to eq("版をまたいで引くときは、並べ替えは使えない")
    end

    it "日時の項目（発症日時）で並べる: 発症が 2025 年の 3 行が、日時の順に並ぶ。リンタの指摘は無い" do
      diagnosis = card("openEHR-EHR-EVALUATION.problem_diagnosis.v1", "at0002")
      onset = card("openEHR-EHR-EVALUATION.problem_diagnosis.v1", "at0077")
      range = { card: onset, operator: "BETWEEN", value: { from: "2025-01-01", to: "2026-01-01" } }
      ascending = described_class.call(columns: [ diagnosis, onset ], conditions: [ range ], order: { card: onset, direction: :asc })
      descending = described_class.call(columns: [ diagnosis, onset ], conditions: [ range ], order: { card: onset, direction: :desc })

      expect(ascending.lint.findings.select(&:error?)).to be_empty
      # 発症日時は日付だけで書かれている。openehr-rails 0.16.0 から、AQL は書かれたまま返す（skoba/anlage#320）
      expect(ascending.rows.map(&:last)).to eq(%w[2025-10-01 2025-11-01 2025-11-01])
      expect(ascending.rows.first.first).to eq("糖尿病性腎症")
      expect(descending.rows.map(&:last)).to eq(%w[2025-11-01 2025-11-01 2025-10-01])
    end

    # 年までの値で期間を書ける（skoba/anlage#339）。エンジンは、年までの値を、その年の値すべてと「同じ」として比べる
    it "期間の条件に、年までの値（2025 〜 2026）を入れると、実行され、発症が 2025 年の 3 行に当たる" do
      diagnosis = card("openEHR-EHR-EVALUATION.problem_diagnosis.v1", "at0002")
      onset = card("openEHR-EHR-EVALUATION.problem_diagnosis.v1", "at0077")
      range = { card: onset, operator: "BETWEEN", value: { from: "2025", to: "2026" } }
      run = described_class.call(columns: [ diagnosis, onset ], conditions: [ range ], order: { card: onset, direction: :asc })

      expect(run.lint.findings).to be_empty
      expect(run).to be_executed
      expect(run.rows.map(&:last)).to eq(%w[2025-10-01 2025-11-01 2025-11-01])
    end

    # 既知の制限 20（openehr 2.6.1 では、月末で順が逆になった）が戻らないことの pin。エンジンは、この比較で並べる
    it "日時そのものの比較は、月末をまたいでも正しい（1 月 31 日の昼は、2 月 1 日の 0 時より前）" do
      earlier = OpenEHR::RM::DataTypes::Quantity::DateTime::DvDateTime.new(value: "2026-01-31T12:00:00Z")
      later = OpenEHR::RM::DataTypes::Quantity::DateTime::DvDateTime.new(value: "2026-02-01T00:00:00Z")

      expect(earlier <=> later).to eq(-1)
    end
  end

  # 引く記録を、テンプレートで絞る（docs/design/s2-template-filter-plan.md、skoba/anlage#330）
  describe "テンプレートで絞る" do
    # demo_initial では、紹介状（jp_referral）の記録はあるが、テンプレートは登録されていない（壇上で登録する）。ここで登録して、索引に入れる
    before do
      template = Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/jp_referral.opt").read)
      template.pathcards = Opt::PathcardExtractor.call(template).cards
      template.save!
    end

    let(:diagnosis) { card(QB_PD_E, "at0002") }

    def template_counts(**selection)
      run = described_class.call(columns: [ diagnosis ], template_id: true, **selection)
      expect(run.error).to be_nil
      expect(run.lint).to be_ok
      run.rows.map(&:first).tally
    end

    it "絞らなければ ProblemList 13 行と紹介状 5 行。ProblemList だけに絞ると 13 行、紹介状だけなら 5 行、両方なら 18 行" do
      expect(template_counts).to eq("ProblemList" => 13, "jp_referral" => 5)
      expect(template_counts(templates: [ "ProblemList" ])).to eq("ProblemList" => 13)
      expect(template_counts(templates: [ "jp_referral" ])).to eq("jp_referral" => 5)
      expect(template_counts(templates: %w[ProblemList jp_referral])).to eq("ProblemList" => 13, "jp_referral" => 5)
    end

    it "索引に無いテンプレートの ID は、組まない。理由を error に持つ（黙って、絞らない AQL にしない）" do
      run = described_class.call(columns: [ diagnosis ], templates: [ "ProblemList", "no_such_template" ])

      expect(run.queries).to be_empty
      expect(run.error).to eq("索引に無いテンプレートでは絞れない（no_such_template）")
      expect(run).not_to be_executed
    end

    it "版をまたいで引くとき、版ごとの AQL に入る" do
      run = described_class.call(columns: [ card(QB_BP_O, "at0004") ], across_versions: true, execute: false,
                                 templates: [ "CardiologyEncounter" ])

      expect(run.queries.size).to eq(2)
      expect(run.queries.map(&:aql)).to all(include('WHERE c/archetype_details/template_id/value MATCHES {"CardiologyEncounter"}'))
    end
  end
end
