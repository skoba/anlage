require "rails_helper"

# skoba/anlage#378: AQL 照会の結果は JavaScript で描かれる（gem の console）ので、リンクは実ブラウザで見る
RSpec.describe "AQL 照会の結果から記録を開く（実ブラウザ）", type: :system, js: true do
  def save_and_open_console
    template = Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/ProblemList.opt").read).tap(&:save!)
    select_patient_in_browser
    visit form_path(template.template_id)
    fill_in "field_problem_diagnosis_at0002", with: "高血圧症"
    click_button "保存"
    expect(page).to have_css("#flash", text: "保存しました")
    visit "/openehr/query"
  end

  it "uid を選ばない問い合わせでも、行の「開く」から記録の画面が開く。集約の結果には列を足さない" do
    save_and_open_console
    fill_in "aql-query", with: "SELECT o/data[at0001]/items[at0002]/value/value AS name FROM EHR e CONTAINS COMPOSITION c " \
                               "CONTAINS EVALUATION o[openEHR-EHR-EVALUATION.problem_diagnosis.v1]"
    click_button "Run query"

    expect(page).to have_css("#aql-columns th", text: "記録")
    expect(all("#aql-rows tr").map { _1.all("td").map(&:text) }).to eq([ %w[高血圧症 開く] ])
    within_window(window_opened_by { click_link "開く" }) do
      expect(page).to have_css("#record_contents", text: "高血圧症")
    end

    fill_in "aql-query", with: "SELECT COUNT(*) AS n FROM EHR e CONTAINS COMPOSITION c"
    click_button "Run query"
    expect(page).to have_css("#aql-rows td", text: "1")
    expect(page).to have_no_css("#aql-columns th", text: "記録")
  end

  it "記録の uid の値を押すと、別のタブで記録の画面が開く。ID でない値はリンクにしない" do
    save_and_open_console
    fill_in "aql-query", with: "SELECT c/uid/value AS uid, o/data[at0001]/items[at0002]/value/value AS name FROM EHR e CONTAINS COMPOSITION c " \
                               "CONTAINS EVALUATION o[openEHR-EHR-EVALUATION.problem_diagnosis.v1]"
    click_button "Run query"

    expect(page).to have_css("#aql-rows td", text: "高血圧症")
    expect(page).to have_css("#aql-rows td:last-child a", text: "開く")
    expect(all("#aql-rows a").map(&:text)).to eq([ Composition.last.uid, "開く" ])
    opened = window_opened_by { click_link Composition.last.uid }
    within_window(opened) do
      expect(page).to have_css("h1", text: "カルテ記録:")
      expect(page).to have_css("#record_contents", text: "高血圧症")
    end
  end
end
