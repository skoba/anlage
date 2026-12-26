require "rails_helper"
require_relative "../support/form1_records"

# 病名登録と 1 号用紙の中段（skoba/anlage#365、docs/design/form1-disease-list-plan.md）。文言は docs/demo/ui-vocabulary.md の写し
RSpec.describe "1 号用紙（傷病名）", type: :request do
  let!(:patient) { spec_patient }

  def document = Nokogiri::HTML(response.body)
  def rows = document.css("#form1_diseases tbody tr.disease").map { |tr| tr.css("td").first(6).map { _1.text.strip } }
  def show(ehr = patient) = get("/patients/#{ehr.ehr_id}/form1")

  def problem_list
    Template.find_by(template_id: "ProblemList") ||
      Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/ProblemList.opt").read).tap(&:save!)
  end

  # 病名登録の OPT（人間作。病名は 0..* の一覧の形だが、帳票は 1 件ぶんを組む）
  def disease_template
    Template.find_by(template_id: "jp_problem_list") ||
      Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/jp_problem_list.opt").read).tap(&:save!)
  end

  def disease_values(name, **others)
    { "problem_diagnosis_at0002" => name, "problem_diagnosis_outcome_at0005" => "2026-12-01" }.merge(others.transform_keys(&:to_s))
  end

  describe "一覧" do
    it "様式の中段の 6 つの列に、病名 1 つを 1 行で、開始の古い順に出す。開始の無い行は最後" do
      commit_disease(patient, "高血圧症", started: "2026-11-02")
      commit_disease(patient, "急性上気道炎", started: "2026-04-10", ended: "2026-04-17", outcome: [ "at0008", "治ゆ" ])
      commit_disease(patient, "腰痛症", outcome: [ "at0015", "中止" ])

      show

      expect(document.css("#form1_diseases thead th").map(&:text).first(6)).to eq(%w[傷病名 職務 開始 終了 転帰 期間満了予定日])
      expect(rows).to eq([ [ "急性上気道炎", "", "2026-04-10", "2026-04-17", "治ゆ", "" ], [ "高血圧症", "", "2026-11-02", "", "", "" ],
                           [ "腰痛症", "", "", "", "中止", "" ] ])
    end

    it "転帰は様式の語で出し、様式に無い値と自由記載は、読み替えずに記録の文字のまま出す" do
      commit_disease(patient, "甲", started: "2026-01-01", outcome: [ "at0014", "Died" ])
      commit_disease(patient, "乙", started: "2026-01-02", outcome: [ "at0009", "軽快" ])
      commit_disease(patient, "丙", started: "2026-01-03", outcome: "転医のため終了")

      show

      expect(rows.map { _1[4] }).to eq(%w[死亡 軽快 転医のため終了])
    end

    it "職務は様式の語（上・外）で、適用保険は区分と名称で出す。書いていなければ空欄" do
      commit_disease(patient, "腰椎捻挫", started: "2026-01-01", coverage: [ "at0014", "労災" ], occupational: [ "at0022", "職務上" ])
      commit_disease(patient, "パーキンソン病", started: "2026-01-02", coverage: [ "at0013", "保険と公費の併用" ], coverage_name: "協会けんぽ・特定医療費",
                                              occupational: [ "at0023", "職務外" ])
      commit_disease(patient, "高血圧症", started: "2026-01-03")

      show

      expect(document.css("#form1_diseases thead th").map(&:text)).to eq(%w[傷病名 職務 開始 終了 転帰 期間満了予定日 適用保険 操作])
      expect(rows.map(&:second)).to eq([ "上", "外", "" ])
      expect(document.css("tr.disease").map { _1.css("td")[6].text }).to eq([ "労災", "保険と公費の併用（協会けんぽ・特定医療費）", "" ])
    end

    it "疑いの病名は「（疑い）」を付け、確定には付けない" do
      commit_disease(patient, "肺炎", started: "2026-01-01", certainty: [ "at0074", "疑い" ])
      commit_disease(patient, "喘息", started: "2026-01-02", certainty: [ "at0076", "確定" ])

      show

      expect(rows.map(&:first)).to eq(%w[肺炎（疑い） 喘息])
    end

    it "時刻つきの日時は、設定した時刻帯の日付で、月までの日付は書かれたまま出す" do
      commit_disease(patient, "甲", started: "2026-03-01T23:30:00Z")
      commit_disease(patient, "乙", started: "2026-04")

      show

      expect(rows.map { _1[2] }).to eq(%w[2026-03-02 2026-04])
    end

    it "同じ記録を修正すると、最新の版だけが 1 行で出る" do
      record = commit_disease(patient, "急性胃炎", started: "2026-05-01")
      commit_disease(patient, "急性胃炎", started: "2026-05-01", ended: "2026-05-08", outcome: [ "at0008", "治ゆ" ], uid: record.uid)

      show

      expect(rows).to eq([ [ "急性胃炎", "", "2026-05-01", "2026-05-08", "治ゆ", "" ] ])
    end

    it "転帰の CLUSTER の無い記録（臨床のプロブレムリスト）、ほかの患者の記録、削除済みの記録は出ない" do
      Opt::RmCompositionCommitter.call(problem_list, { "problem_diagnosis_at0002" => "2型糖尿病" }, ehr: patient)
      commit_disease(spec_patient("SPEC-OTHER"), "他の患者の病名", started: "2026-01-01")
      deleted = commit_disease(patient, "誤登録", started: "2026-01-01")
      OpenehrRails::Rm::CompositionCommitter.delete(uid: deleted.uid, ehr: patient)

      show

      expect(rows).to be_empty
      expect(response.body).to include("登録された病名はまだありません。")
    end

    # skoba/anlage#374
    it "削除した病名は、表の外の折りたたみから記録の画面を開ける。ほかの患者の分は出ず、無ければ折りたたみも出さない" do
      disease_template
      post "/patients/#{patient.ehr_id}/select"
      post "/compositions/jp_problem_list", params: { values: disease_values("誤登録") }
      deleted = Composition.last
      other = commit_disease(spec_patient("SPEC-OTHER"), "他の患者の病名", started: "2026-01-01")
      OpenehrRails::Rm::CompositionCommitter.delete(uid: other.uid, ehr: other.ehr)
      show
      expect(document.at_css("details#form1_deleted")).to be_nil

      delete "/compositions/#{deleted.id}"
      show

      expect(rows).to be_empty
      expect(document.at_css("details#form1_deleted summary").text).to eq("削除した病名（1 件）")
      expect(document.css("details#form1_deleted a").map { [ _1.text, _1["href"] ] }).to eq([ [ "誤登録", "/compositions/#{deleted.id}" ] ])
    end

    it "病名登録のテンプレートで、病名だけを書いた記録も出る（黙って消さない）" do
      allow(Charts::Form1).to receive(:registration_templates).and_return([ problem_list ])
      Opt::RmCompositionCommitter.call(problem_list, { "problem_diagnosis_at0002" => "頭痛" }, ehr: patient)

      show

      expect(rows).to eq([ [ "頭痛", "", "", "", "", "" ] ])
    end

    it "無い患者は 404。患者の画面から 1 号用紙へ進める" do
      get "/patients/no-such-ehr/form1"
      expect(response).to have_http_status(:not_found)

      get "/patients/#{patient.ehr_id}"
      expect(document.at_css("a#form1_link")["href"]).to eq("/patients/#{patient.ehr_id}/form1")
    end
  end

  describe "病名の登録と修正" do
    it "転帰の CLUSTER を持つテンプレートが無ければ、登録のボタンを出さずに案内を出す" do
      problem_list
      show

      expect(document.css("form[action$='/form1/register']")).to be_empty
      expect(document.at_css("#form1_no_template").text).to include("病名登録のテンプレートが未登録です")
    end

    context "病名登録のテンプレートがあるとき" do
      before { disease_template }

      def field_next = document.at_css("form input[name=next]")&.[]("value")

      it "ほかの患者を選んでいても、この患者を選び直して帳票へ進み、保存すると 1 号用紙に戻る" do
        select_patient("SPEC-OTHER")
        show
        form = document.at_css("form[action$='/form1/register']")
        expect(form.at_css("button").text).to eq("病名を登録")

        post form["action"], params: { template_id: form.at_css("input[name=template_id]")["value"] }
        expect(response).to redirect_to("/forms/jp_problem_list?next=form1")
        follow_redirect!
        expect(field_next).to eq("form1")

        post "/compositions/jp_problem_list", params: { next: "form1", values: disease_values("頭痛") }
        expect(response).to redirect_to("/patients/#{patient.ehr_id}/form1")
        follow_redirect!
        expect(rows.map(&:first)).to eq([ "頭痛" ])
      end

      it "入力の誤りで戻った帳票も、1 号用紙に戻る印を持ち続ける" do
        select_patient
        post "/compositions/jp_problem_list", params: { next: "form1", values: { "problem_diagnosis_at0002" => "" } }

        expect(response).to have_http_status(:unprocessable_content)
        expect(field_next).to eq("form1")
      end

      it "行の「修正」から直すと、ほかの患者を選んでいても、その記録の患者の 1 号用紙に戻る" do
        select_patient
        post "/compositions/jp_problem_list", params: { values: disease_values("頭痛") }
        select_patient("SPEC-OTHER")

        show
        link = document.at_css("tr.disease a.edit-disease")
        expect(link.text).to eq("修正")
        get link["href"]
        expect(field_next).to eq("form1")

        patch "/compositions/#{Composition.last.id}", params: { next: "form1", values: disease_values("片頭痛") }
        expect(response).to redirect_to("/patients/#{patient.ehr_id}/form1")
        follow_redirect!
        expect(rows.map(&:first)).to eq([ "片頭痛" ])
      end

      it "帳票に書いた開始・終了・転帰・診断確度・職務・適用保険が、1 号用紙の行に出て、修正の帳票にも読み戻される" do
        select_patient
        post "/compositions/jp_problem_list", params: { next: "form1", values: disease_values(
          "急性上気道炎", problem_diagnosis_at0073: "at0074", problem_diagnosis_outcome_at0001: "at0008", problem_diagnosis_outcome_at0006: "2026-12-08",
          applicable_coverage_at0002: "at0011", applicable_coverage_at0005: "協会けんぽ", applicable_coverage_at0009: "at0023") }
        follow_redirect!

        expect(rows).to eq([ [ "急性上気道炎（疑い）", "外", "2026-12-01", "2026-12-08", "治ゆ", "" ] ])
        expect(document.css("tr.disease td")[6].text).to eq("保険のみ（協会けんぽ）")

        get document.at_css("tr.disease a.edit-disease")["href"]
        expect(document.at_css("#field_applicable_coverage_at0005")["value"]).to eq("協会けんぽ")
        expect(document.at_css("#field_problem_diagnosis_outcome_at0001 option[selected]").text).to eq("治ゆ")
      end

      it "病名と診療開始日は必須。どちらかが無ければ保存しない" do
        select_patient
        [ { "problem_diagnosis_at0002" => "頭痛" }, { "problem_diagnosis_outcome_at0005" => "2026-12-01" } ].each do |values|
          post "/compositions/jp_problem_list", params: { next: "form1", values: values }
          expect(response).to have_http_status(:unprocessable_content)
        end
        expect(Composition.count).to eq(0)
      end

      it "病名登録のテンプレートでない帳票には進めない。決まった値でない next は、使わない" do
        post "/patients/#{patient.ehr_id}/form1/register", params: { template_id: "no-such" }
        expect(response).to have_http_status(:not_found)

        select_patient
        post "/compositions/jp_problem_list", params: { next: "https://example.com/", values: disease_values("頭痛") }
        expect(response).to redirect_to("/compositions/#{Composition.last.id}")
      end
    end
  end
end
