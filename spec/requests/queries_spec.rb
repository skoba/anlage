require "rails_helper"

# クエリビルダーの画面（docs/design/s2-query-builder-plan.md 6.4）。状態はすべて URL のパラメータ。
# 文言は docs/demo/ui-vocabulary.md（正典）の写し。データは demo_initial（rake demo:reset の初期状態）、
# カードの参照（<template_id>|<path>）は実物の path。
RSpec.describe "クエリビルダー", type: :request do
  QB_BP_PATH = "/content[openEHR-EHR-OBSERVATION.blood_pressure.v2]/data[at0001]/events[at0006]/data[at0003]/items[at0004]/value".freeze
  QB_PD_ROOT = "/content[openEHR-EHR-EVALUATION.problem_diagnosis.v1]".freeze
  QB_SYSTOLIC = "CardiologyEncounter|#{QB_BP_PATH}".freeze
  QB_DIAGNOSIS = "ProblemList|#{QB_PD_ROOT}/data[at0001]/items[at0002]/value".freeze
  QB_CERTAINTY = "ProblemList|#{QB_PD_ROOT}/data[at0001]/items[at0073]/value".freeze
  QB_ONSET = "ProblemList|#{QB_PD_ROOT}/data[at0001]/items[at0077]/value".freeze

  before { Evaluation::Datasets.build("demo_initial") }

  def doc = Nokogiri::HTML(response.body)
  def texts(selector) = doc.css(selector).map { _1.text.strip.squish }

  it "見出しと検索の入力が出て、項目を選ぶ前は AQL を出さない" do
    get "/queries/new"

    expect(response).to have_http_status(:ok)
    expect(texts("main#workspace > h1")).to eq([ "クエリビルダー" ])
    expect(doc.at_css("label[for=q]").text.strip).to eq("探したい項目")
    expect(doc.at_css("input[type=submit][name=search]")["value"]).to eq("検索")
    expect(texts("#query_columns p")).to eq([ "表示する項目を選ぶと、AQL が組まれます。" ])
    expect(doc.at_css("#query_aql")).to be_nil
  end

  it "検索するとカードが出て、カードごとに「表示する項目に足す」「条件に足す」のボタンがある" do
    get "/queries/new", params: { q: "収縮期" }

    card = doc.css("#query_candidates .pathcard").find { _1.at_css("h2").text.strip == "収縮期" }
    expect(card.text).to include("CardiologyEncounter", "at0004")
    expect(card.css("button").map { [ _1["name"], _1["value"], _1.text.strip ] })
      .to eq([ [ "add_column", QB_SYSTOLIC, "表示する項目に足す" ], [ "add_condition", QB_SYSTOLIC, "条件に足す" ] ])
  end

  it "項目を足すと「表示する項目」に並び、AQL と検査の結果（指摘なし）が出る。実行はまだしない" do
    get "/queries/new", params: { add_column: QB_SYSTOLIC }

    expect(texts("#query_columns li .card-label")).to eq([ "収縮期（CardiologyEncounter）" ])
    expect(doc.css("#query_columns input[type=hidden][name='columns[]']").map { _1["value"] }).to eq([ QB_SYSTOLIC ])
    expect(doc.at_css("#query_aql pre").text).to eq(<<~AQL.chomp)
      SELECT o/data[at0001]/events[at0006]/data[at0003]/items[at0004]/value/magnitude
      FROM EHR e CONTAINS COMPOSITION c CONTAINS OBSERVATION o[openEHR-EHR-OBSERVATION.blood_pressure.v2]
    AQL
    expect(texts("#query_lint p")).to eq([ "指摘はありません。" ])
    expect(doc.at_css("#query_result")).to be_nil
    expect(doc.at_css("input[type=submit][name=run]")["value"]).to eq("実行")
  end

  it "条件の入力は種類で変わる: 数値は演算子と値、値集合はコードのチェック（表示つき）、日付は範囲、文字列は一致・含むと値" do
    get "/queries/new", params: { columns: [ QB_DIAGNOSIS ], conditions: { "0" => { card: QB_SYSTOLIC }, "1" => { card: QB_CERTAINTY },
                                                                       "2" => { card: QB_ONSET }, "3" => { card: QB_DIAGNOSIS } } }

    number, code, date, text = doc.css("#query_conditions li")
    expect(number.css("select[name='conditions[0][operator]'] option").map { _1["value"] }).to eq(%w[> >= < <= = OUTSIDE])
    expect(number.at_css("input[name='conditions[0][value]']")).to be_present
    expect(code.css("input[type=checkbox][name='conditions[1][values][]']").map { _1["value"] }).to eq(%w[at0074 at0075 at0076])
    expect(code.css("label").map { _1.text.strip }).to eq([ "疑い", "推定", "確定", "未記入を含む", "前の条件と「または」でつなぐ" ])
    expect(date.css("input").map { _1["name"] }).to include("conditions[2][from]", "conditions[2][to]")
    expect(text.css("select[name='conditions[3][operator]'] option").map { [ _1["value"], _1.text.strip ] }).to eq([ [ "=", "一致" ], [ "CONTAINS", "含む" ] ])
    expect(text.at_css("input[name='conditions[3][value]']")).to be_present
  end

  it "実行: 収縮期 > 110 で 8 行（血圧 v2 の 11 件のうち、88・96・104 が外れる）。見出しはカードの名前" do
    get "/queries/new", params: { columns: [ QB_SYSTOLIC ], conditions: { "0" => { card: QB_SYSTOLIC, operator: ">", value: "110" } }, run: "実行" }

    expect(doc.at_css("#query_aql pre").text).to end_with("/items[at0004]/value/magnitude > 110")
    expect(texts("#query_result p")).to eq([ "8 行" ])
    expect(texts("#query_result th")).to eq([ "収縮期" ])
    expect(texts("#query_result td")).to match_array(%w[148.0 152.0 138.0 134.0 132.0 128.0 126.0 118.0])
  end

  it "実行: 診断確度のコード at0074（疑い）を選び、テンプレートも表示すると、ProblemList の 3 行と紹介状の 4 行（血液内科への紹介状 3 通を含む）" do
    get "/queries/new", params: { columns: [ QB_DIAGNOSIS ], template_id: "1",
                                  conditions: { "0" => { card: QB_CERTAINTY, values: [ "at0074" ] } }, run: "実行" }

    expect(doc.at_css("#query_aql pre").text).to include('value/defining_code/code_string MATCHES {"at0074"}')
    expect(texts("#query_result th")).to eq([ "テンプレート", "プロブレム・診断名" ])
    expect(doc.css("#query_result tbody tr").map { |row| row.css("td").map { _1.text.strip } })
      .to match_array([ [ "ProblemList", "高血圧症" ], [ "ProblemList", "起立性低血圧" ], [ "ProblemList", "狭心症" ], [ "jp_referral", "狭心症" ],
                       [ "jp_referral", "白血病" ], [ "jp_referral", "悪性リンパ腫" ], [ "jp_referral", "多発性骨髄腫" ] ])
  end

  it "以前の URL（composition_name=1）も、テンプレートの列として受ける（skoba/anlage#183）" do
    get "/queries/new", params: { columns: [ QB_DIAGNOSIS ], composition_name: "1",
                                  conditions: { "0" => { card: QB_CERTAINTY, values: [ "at0074" ] } }, run: "実行" }

    expect(doc.at_css("#query_aql pre").text).to include("SELECT c/archetype_details/template_id/value,")
    expect(texts("#query_result th")).to eq([ "テンプレート", "プロブレム・診断名" ])
    expect(doc.at_css("input#template_id")["checked"]).to be_present
  end

  it "該当が無ければ「該当する記録はありません。」" do
    get "/queries/new", params: { columns: [ QB_SYSTOLIC ], conditions: { "0" => { card: QB_SYSTOLIC, operator: ">", value: "300" } }, run: "実行" }

    expect(texts("#query_result p")).to eq([ "該当する記録はありません。" ])
  end

  it "組めない選択（数値でない値、ENTRY が 2 つ）は実行せず、理由を出す" do
    get "/queries/new", params: { columns: [ QB_SYSTOLIC ], conditions: { "0" => { card: QB_SYSTOLIC, operator: ">", value: "高い" } }, run: "実行" }
    expect(texts("#query_error")).to eq([ "実行しませんでした: 収縮期 の値 \"高い\" は数値ではない" ])
    expect(doc.at_css("#query_result")).to be_nil

    get "/queries/new", params: { columns: [ QB_SYSTOLIC, QB_DIAGNOSIS ] }
    expect(texts("#query_error").first).to start_with("実行しませんでした: 1 つのクエリで使える ENTRY のアーキタイプは 1 つ")
  end

  it "外す: 項目と条件をボタンで外せる。条件に入れた値はほかの操作でも残る" do
    state = { columns: [ QB_SYSTOLIC, QB_DIAGNOSIS ], conditions: { "0" => { card: QB_SYSTOLIC, operator: ">=", value: "110" }, "1" => { card: QB_CERTAINTY, values: [ "at0075" ] } } }

    get "/queries/new", params: state.merge(remove_column: QB_DIAGNOSIS)
    expect(texts("#query_columns li .card-label")).to eq([ "収縮期（CardiologyEncounter）" ])
    expect(doc.at_css("select[name='conditions[0][operator]'] option[selected]")["value"]).to eq(">=")
    expect(doc.at_css("input[name='conditions[0][value]']")["value"]).to eq("110")
    expect(doc.css("input[name='conditions[1][values][]'][checked]").map { _1["value"] }).to eq([ "at0075" ])

    get "/queries/new", params: state.merge(remove_condition: "0")
    expect(texts("#query_conditions li .card-label")).to eq([ "診断確度（ProblemList）" ])
    expect(doc.css("input[name='conditions[0][values][]'][checked]").map { _1["value"] }).to eq([ "at0075" ])
  end

  it "active のカードに無い参照は捨てて、その旨を出す" do
    get "/queries/new", params: { columns: [ QB_SYSTOLIC, "Nowhere|/content[x]/value" ] }

    expect(texts("#query_columns li .card-label")).to eq([ "収縮期（CardiologyEncounter）" ])
    expect(texts("#query_dropped")).to eq([ "いまのテンプレートに無い項目を 1 件外しました。" ])
  end

  it "URL に AQL を渡しても実行しない（実行するのはビルダーが組んだ AQL だけ）" do
    get "/queries/new", params: { aql: "SELECT c/name/value FROM EHR e CONTAINS COMPOSITION c", run: "実行" }

    expect(doc.at_css("#query_aql")).to be_nil
    expect(doc.at_css("#query_result")).to be_nil
  end

  it "共通ナビに「クエリビルダー」があり、この画面で印が付く" do
    get "/queries/new"

    nav = doc.css("nav#app_nav a").map { [ _1.text.strip, _1["href"], _1["aria-current"] ] }
    expect(nav).to include([ "クエリビルダー", "/queries/new", "page" ])
    expect(nav.map(&:first)).to eq(%w[患者 テンプレート カルテ記録一覧 パスカード検索 クエリビルダー] + [ "AQL 照会" ])
  end
  # docs/design/s2-query-builder-plan.md 7.4（R-20261125-6）
  describe "未記入を含む、範囲の外、どちらかを満たす" do
    let(:diastolic) { QB_SYSTOLIC.sub("items[at0004]", "items[at0005]") }
    let(:systolic_path) { "o/data[at0001]/events[at0006]/data[at0003]/items[at0004]/value/magnitude" }
    let(:diastolic_path) { "o/data[at0001]/events[at0006]/data[at0003]/items[at0005]/value/magnitude" }

    it "入力: 値集合に「未記入を含む」、数値の演算子に「範囲の外」、2 つめ以降の条件に「前の条件と『または』でつなぐ」" do
      get "/queries/new", params: { columns: [ QB_DIAGNOSIS ], conditions: { "0" => { card: QB_CERTAINTY }, "1" => { card: QB_SYSTOLIC } } }

      first, second = doc.css("#query_conditions li")
      expect(first.at_css("input[type=checkbox][name='conditions[0][include_missing]']")).to be_present
      expect(first.at_css("label[for=condition_0_include_missing]").text.strip).to eq("未記入を含む")
      expect(first.at_css("input[name='conditions[0][or]']")).to be_nil
      expect(second.css("select[name='conditions[1][operator]'] option").map { [ _1.text, _1["value"] ] })
        .to eq([ [ ">", ">" ], [ ">=", ">=" ], [ "<", "<" ], [ "<=", "<=" ], [ "=", "=" ], [ "範囲の外", "OUTSIDE" ] ])
      expect(second.at_css("input[type=checkbox][name='conditions[1][or]']")).to be_present
      expect(second.at_css("label[for=condition_1_or]").text.strip).to eq("前の条件と「または」でつなぐ")
      expect(second.at_css("input[name='conditions[1][include_missing]']")).to be_nil
    end

    it "実行: 診断確度「確定」に未記入を含めると、確定の 9 行と、確度の記載が無い紹介状の 1 行" do
      get "/queries/new", params: { columns: [ QB_DIAGNOSIS ], run: "実行",
                                    conditions: { "0" => { card: QB_CERTAINTY, values: [ "at0076" ], include_missing: "1" } } }

      certainty = "ev/data[at0001]/items[at0073]/value"
      expect(doc.at_css("#query_aql pre").text.lines.last)
        .to eq(%|WHERE (#{certainty}/defining_code/code_string MATCHES {"at0076"} OR NOT EXISTS #{certainty})|)
      expect(texts("#query_result tbody td"))
        .to match_array(%w[2型糖尿病 2型糖尿病 2型糖尿病 糖尿病性腎症 高血圧症 高血圧症 鉄欠乏性貧血 脂質異常症 慢性腎臓病 花粉症])
      expect(doc.at_css("input[name='conditions[0][include_missing]']")["checked"]).to be_present
    end

    it "実行: 収縮期が 100〜110 の外で 10 行（104 だけが中）。「範囲の外」のときは入力が「下限」「上限」に替わる" do
      get "/queries/new", params: { columns: [ QB_SYSTOLIC ], run: "実行",
                                    conditions: { "0" => { card: QB_SYSTOLIC, operator: "OUTSIDE", low: "100", high: "110" } } }

      expect(doc.at_css("#query_aql pre").text.lines.last).to eq("WHERE (#{systolic_path} < 100 OR #{systolic_path} > 110)")
      expect(texts("#query_result tbody td")).to match_array(%w[148.0 152.0 138.0 134.0 88.0 96.0 132.0 128.0 126.0 118.0])
      item = doc.at_css("#query_conditions li")
      expect(item.css("input[type=text]").map { [ _1["name"], _1["value"], _1["aria-label"] ] })
        .to eq([ [ "conditions[0][low]", "100", "下限" ], [ "conditions[0][high]", "110", "上限" ] ])
      expect(item.text.squish).to include("より低い、または", "より高い")
    end

    it "「範囲の外」を選んだだけ（下限・上限が空）では実行せず、理由を出す" do
      get "/queries/new", params: { columns: [ QB_SYSTOLIC ], run: "実行", conditions: { "0" => { card: QB_SYSTOLIC, operator: "OUTSIDE", value: "110" } } }

      expect(texts("#query_error")).to eq([ "実行しませんでした: 収縮期 の範囲の外には、下限と上限の両方が要る" ])
      expect(doc.at_css("input[name='conditions[0][low]']")).to be_present
    end

    it "実行: 収縮期 >= 140 または拡張期 >= 80 で 7 行。条件のあいだに、つなぎ方（かつ／または）が出る" do
      get "/queries/new", params: { columns: [ QB_SYSTOLIC, diastolic ], run: "実行",
                                    conditions: { "0" => { card: QB_SYSTOLIC, operator: ">=", value: "140" },
                                                  "1" => { card: diastolic, operator: ">=", value: "80", or: "1" },
                                                  "2" => { card: QB_SYSTOLIC, operator: "<", value: "200" } } }

      expect(doc.at_css("#query_aql pre").text.lines.last)
        .to eq("WHERE (#{systolic_path} >= 140 OR #{diastolic_path} >= 80) AND #{systolic_path} < 200")
      expect(doc.css("#query_result tbody tr").map { |row| row.css("td").map { _1.text.strip } })
        .to match_array([ %w[148.0 86.0], %w[152.0 92.0], %w[138.0 84.0], %w[134.0 82.0], %w[132.0 94.0], %w[128.0 92.0], %w[126.0 88.0] ])
      expect(texts("#query_conditions li .connector")).to eq(%w[または かつ])
      expect(doc.at_css("input[name='conditions[1][or]']")["checked"]).to be_present
    end
  end
  # docs/design/s2-cross-version-plan.md 5 節（skoba/anlage#154、R-20261125-10）。対応の表は、この spec の中で active の行を渡す
  # （リポジトリの表の行は、レビューが済むまで pending）。blood_pressure.v1 の記録（150／95）を 1 件足す
  describe "版をまたいで引く" do
    let(:bp) { "openEHR-EHR-OBSERVATION.blood_pressure" }
    let(:active_mappings) do
      QueryBuilder::VersionMappings.new(%w[at0004 at0005].map do |at_code|
        { "concept" => bp, "at_code" => at_code, "versions" => %w[v1 v2], "source" => "spec",
          "reviewed_by" => "Kobayashi, Shinji", "reviewed_at" => Date.new(2026, 11, 25) }
      end)
    end

    before do
      template = Template.active.find_by!(template_id: "patient_blood_pressure.v1")
      commit = Opt::RmCompositionCommitter.call(template, { "blood_pressure_systolic" => "150", "blood_pressure_diastolic" => "95" })
      template.compositions.create!(rm_composition: commit.canonical_hash, uid: commit.uid)
    end

    it "項目を選ぶと、チェック「版をまたいで引く」が出る" do
      get "/queries/new", params: { columns: [ QB_SYSTOLIC ] }

      expect(doc.at_css("input[type=checkbox][name=across_versions]")).to be_present
      expect(doc.at_css("label[for=across_versions]").text.strip).to eq("版をまたいで引く")
    end

    it "実行: 版ごとの AQL を見出しつきで並べ、v1 と v2 の行を 1 つの表に出す。先頭の列は「アーキタイプの版」" do
      allow(QueryBuilder::VersionMappings).to receive(:default).and_return(active_mappings)

      get "/queries/new", params: { columns: [ QB_SYSTOLIC ], across_versions: "1", run: "実行",
                                    conditions: { "0" => { card: QB_SYSTOLIC, operator: ">=", value: "120" } } }

      expect(texts("#query_aql h3")).to eq([ "#{bp}.v1", "#{bp}.v2" ])
      expect(doc.css("#query_aql pre").map { _1.text.lines[1] }).to eq(%w[v1 v2].map do |version|
        "FROM EHR e CONTAINS COMPOSITION c CONTAINS OBSERVATION o[#{bp}.#{version}]\n"
      end)
      expect(texts("#query_result thead th")).to eq(%w[アーキタイプの版 収縮期])
      expect(doc.css("#query_result tbody tr").map { |row| row.css("td").map { _1.text.strip } })
        .to eq([
          [ "#{bp}.v1", "162.0" ], [ "#{bp}.v1", "158.0" ], [ "#{bp}.v1", "146.0" ],
          [ "#{bp}.v1", "128.0" ], [ "#{bp}.v1", "142.0" ], [ "#{bp}.v1", "150.0" ],
          [ "#{bp}.v2", "148.0" ], [ "#{bp}.v2", "152.0" ], [ "#{bp}.v2", "138.0" ],
          [ "#{bp}.v2", "134.0" ], [ "#{bp}.v2", "132.0" ], [ "#{bp}.v2", "128.0" ],
          [ "#{bp}.v2", "126.0" ]
        ])
      expect(doc.at_css("input[name=across_versions]")["checked"]).to be_present
    end

    it "チェックしなければ、選んだ版だけを引く（これまでどおり）" do
      allow(QueryBuilder::VersionMappings).to receive(:default).and_return(active_mappings)

      get "/queries/new", params: { columns: [ QB_SYSTOLIC ], run: "実行" }

      expect(texts("#query_result thead th")).to eq(%w[収縮期])
      expect(texts("#query_result tbody td")).to eq(%w[148.0 152.0 138.0 134.0 88.0 96.0 104.0 132.0 128.0 126.0 118.0])
      expect(doc.css("#query_aql h3")).to be_empty
    end

    it "対応の無い項目（プロブレム・診断名）では実行せず、理由を出す" do
      get "/queries/new", params: { columns: [ QB_DIAGNOSIS ], across_versions: "1", run: "実行" }

      expect(texts("#query_error"))
        .to eq([ "実行しませんでした: 版の対応が無い項目がある: プロブレム・診断名（openEHR-EHR-EVALUATION.problem_diagnosis.v1 at0002）" ])
      expect(doc.at_css("#query_result")).to be_nil
    end

    # R-20261125-11: リポジトリの表の血圧の 2 行が active。表を差し替えなくても引ける
    it "リポジトリの表のままで、収縮期を版をまたいで引ける" do
      get "/queries/new", params: { columns: [ QB_SYSTOLIC ], across_versions: "1", run: "実行" }

      table = doc.css("#query_result tbody tr").map { |row| row.css("td").map { _1.text.strip } }
      expected = QueryBuilder::Runner.call(across_versions: true, mappings: active_mappings,
                                           columns: [ QueryBuilder::Corpus.active.find(QB_SYSTOLIC) ])

      expect(doc.at_css("#query_error")).to be_nil
      expect(table.map(&:first).uniq).to eq([ "#{bp}.v1", "#{bp}.v2" ])
      expect(table).to eq(expected.rows.map { |row| row.map(&:to_s) })
    end
  end
  # 別名で出た理由と、「対応させない」行だけに当たったときの案内（R-20261125-11、skoba/anlage#152）。demo_initial の索引
  describe "別名で出た理由と、特定できない語の案内" do
    it "別名で出た候補のカードに「別名「<語>」で一致」と出る（BMI）。字面で当たった候補には出ない（収縮期）" do
      get "/queries/new", params: { q: "BMI" }
      expect(texts("#query_candidates .pathcard .alias-reason")).to eq([ "別名「BMI」で一致" ] * 2)

      get "/queries/new", params: { q: "収縮期" }
      expect(doc.css("#query_candidates .pathcard")).not_to be_empty
      expect(doc.css("#query_candidates .alias-reason")).to be_empty
    end

    it "「対応させない」行だけに当たって 0 件のときは、その語だけでは項目を特定できないと案内する（体格指数）" do
      get "/queries/new", params: { q: "体格指数" }

      expect(doc.at_css("#query_candidates")).to be_nil
      expect(texts("#search-guidance")).to eq([ "「体格指数」だけでは、項目を特定できません。ほかの語と組み合わせて探してください。" ])
    end
  end

  # 並べ替え（docs/design/s4-nl-aql-plan.md 13 節。skoba/anlage#242）。文言は docs/demo/ui-vocabulary.md
  describe "並べ替え" do
    it "表示する項目があると、並べ替える項目（「並べ替えない」と、選んだ項目）と、向き（昇順・降順）を選べる" do
      get "/queries/new", params: { columns: [ QB_SYSTOLIC ] }

      expect(doc.at_css("label[for=order]").text.strip).to eq("並べ替え")
      expect(doc.css("select#order option").map { |option| [ option.text, option["value"] ] })
        .to eq([ [ "並べ替えない", "" ], [ "収縮期（CardiologyEncounter）", QB_SYSTOLIC ] ])
      expect(doc.css("select#order_direction option").map { |option| [ option.text, option["value"] ] }).to eq([ %w[昇順 asc], %w[降順 desc] ])
      expect(texts("#query_aql pre").first).not_to include("ORDER BY")
    end

    it "項目と向きを選んで実行すると、ORDER BY が付き、行がその順に並ぶ" do
      get "/queries/new", params: { columns: [ QB_SYSTOLIC ], conditions: { "0" => { card: QB_SYSTOLIC, operator: ">=", value: "130" } },
                                    order: QB_SYSTOLIC, order_direction: "desc", run: "実行" }

      expect(texts("#query_aql pre").first).to end_with("/items[at0004]/value/magnitude DESC")
      expect(texts("#query_result tbody td")).to eq(%w[152.0 148.0 138.0 134.0 132.0])
      expect(doc.at_css("select#order option[selected]")["value"]).to eq(QB_SYSTOLIC)
      expect(doc.at_css("select#order_direction option[selected]")["value"]).to eq("desc")
    end

    it "日時の項目（発症日時）でも並べられる" do
      get "/queries/new", params: { columns: [ QB_ONSET ], conditions: { "0" => { card: QB_ONSET, operator: "BETWEEN", from: "2025-01-01", to: "2026-01-01" } },
                                    order: QB_ONSET, order_direction: "desc", run: "実行" }

      expect(doc.at_css("#query_error")).to be_nil
      expect(texts("#query_aql pre").first).to end_with("ORDER BY ev/data[at0001]/items[at0077]/value DESC")
      expect(texts("#query_result tbody td")).to eq(%w[2025-11-01 2025-11-01 2025-10-01])
    end

    it "索引に無い項目の並べ替えは、外す" do
      get "/queries/new", params: { columns: [ QB_SYSTOLIC ], order: "NoSuch|/x", run: "実行" }

      expect(texts("#query_aql pre").first).not_to include("ORDER BY")
      expect(doc.at_css("#query_result")).to be_present
    end
  end

  # 引く記録を、テンプレートで絞る（docs/design/s2-template-filter-plan.md 4.2、skoba/anlage#330）。文言は語彙表の写し
  describe "テンプレートで絞る" do
    # demo_initial では、紹介状（jp_referral）の記録はあるが、テンプレートは登録されていない（壇上で登録する）。ここで登録して、索引に入れる
    before do
      template = Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/jp_referral.opt").read)
      template.pathcards = Opt::PathcardExtractor.call(template).cards
      template.save!
    end

    def filter_boxes = doc.css("#query_templates input[type=checkbox][name='templates[]']")

    it "同じアーキタイプがいくつものテンプレートにあるとき、「引く記録のテンプレート」の欄が出る。はじめは、どれも選ばれていない" do
      get "/queries/new", params: { columns: [ QB_DIAGNOSIS ] }

      expect(doc.at_css("#query_templates legend").text.strip).to eq("引く記録のテンプレート")
      expect(filter_boxes.map { _1["value"] }).to match_array(%w[ProblemList jp_referral])
      expect(filter_boxes.map { _1["checked"] }).to all(be_nil)
      expect(texts("#query_templates p")).to eq([ "選ばなければ、テンプレートを問わずに引きます。" ])
      expect(doc.at_css("#query_aql pre").text).not_to include("WHERE")
    end

    it "選ぶと、AQL の WHERE に入り、結果がそのテンプレートの記録だけになる。選んだ状態は、欄に残る" do
      get "/queries/new", params: { columns: [ QB_DIAGNOSIS ], template_id: "1", templates: [ "jp_referral" ], run: "実行" }

      expect(doc.at_css("#query_aql pre").text).to end_with('WHERE c/archetype_details/template_id/value MATCHES {"jp_referral"}')
      expect(texts("#query_result p")).to eq([ "5 行" ])
      expect(doc.css("#query_result tbody tr td:first-child").map { _1.text.strip }.uniq).to eq([ "jp_referral" ])
      expect(filter_boxes.select { _1["checked"] }.map { _1["value"] }).to eq([ "jp_referral" ])
    end

    it "選ばない URL（いままでの URL）は、いままでと同じ結果（18 行）" do
      get "/queries/new", params: { columns: [ QB_DIAGNOSIS ], run: "実行" }

      expect(texts("#query_result p")).to eq([ "18 行" ])
    end

    # 選択肢が 1 つでも、欄を出す（計画書 8.2 のイ、R-20261130-1）。索引に無いテンプレートの記録があると、1 つに絞っても行が変わる
    it "選択肢が 1 つしか無いアーキタイプでも、欄を出す" do
      bmi = QueryBuilder::Corpus.active.cards.find { |card| card.dig("identity", "template_id") == "bmi_calculation" }
      get "/queries/new", params: { columns: [ QueryBuilder::Corpus.ref(bmi) ] }

      expect(filter_boxes.map { _1["value"] }).to eq([ "bmi_calculation" ])
    end

    it "索引にテンプレートが 1 つしか無いあいだ（紹介状のテンプレートを登録する前）も、欄が出て、絞れる（18 行が 13 行）" do
      Template.find_by!(template_id: "jp_referral").destroy!
      get "/queries/new", params: { columns: [ QB_DIAGNOSIS ], templates: [ "ProblemList" ], run: "実行" }

      expect(filter_boxes.map { _1["value"] }).to eq([ "ProblemList" ])
      expect(texts("#query_result p")).to eq([ "13 行" ])
    end

    it "項目を選ぶ前は、欄を出さない（選択肢が無い）" do
      get "/queries/new"

      expect(doc.at_css("#query_templates")).to be_nil
    end

    it "索引に無いテンプレートの ID が URL にあるときは、実行せず、理由を出す。欄に残るので、外せる" do
      get "/queries/new", params: { columns: [ QB_DIAGNOSIS ], templates: [ "no_such_template" ], run: "実行" }

      expect(response.body).to include("実行しませんでした: 索引に無いテンプレートでは絞れない（no_such_template）")
      expect(doc.at_css("#query_result")).to be_nil
      expect(filter_boxes.select { _1["checked"] }.map { _1["value"] }).to eq([ "no_such_template" ])
    end
  end
end
