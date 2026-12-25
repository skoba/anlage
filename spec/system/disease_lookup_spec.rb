require "rails_helper"
require_relative "../support/disease_lookup"

# 病名を検索して選ぶ操作（skoba/anlage#369）。候補の表示・選択・書き換えは JavaScript なので、実ブラウザで見る
RSpec.describe "病名の検索（実ブラウザ）", type: :system, js: true do
  before do
    load_disease_master
    lookup_template
    select_patient_in_browser
    visit form_path("jp_problem_list")
    fill_in "field_problem_diagnosis_outcome_at0005", with: Date.new(2026, 12, 1)
  end

  def code = find("#field_problem_diagnosis_at0002__code", visible: :all).value

  it "カナの一部で候補を出し、選ぶと名称とコードが入り、保存される" do
    fill_in "field_problem_diagnosis_at0002", with: "けつあつ"
    click_button "高血圧症"

    expect(page).to have_css(".lookup-code", text: "コード 20061593")
    expect(page).to have_field("field_problem_diagnosis_at0002", with: "高血圧症")
    expect(page).to have_no_css(".lookup-results", visible: :visible)
    click_button "保存"

    expect(page).to have_css("#flash", text: "保存しました")
    expect(JSON.generate(Composition.last.rm_composition)).to include("20061593")
  end

  it "選んだあとに名称を書き換えると、コードを外す。候補が無ければ、その旨を出し、そのまま保存できる" do
    fill_in "field_problem_diagnosis_at0002", with: "糖尿"
    click_button "２型糖尿病"
    expect(code).to eq("20050020")

    fill_in "field_problem_diagnosis_at0002", with: "原因不明の頭痛"
    expect(page).to have_css(".lookup-code", text: "候補はありません")
    expect(code).to eq("")
    click_button "保存"

    expect(page).to have_css("#flash", text: "保存しました")
    expect(JSON.generate(Composition.last.rm_composition)).to include("原因不明の頭痛")
  end
end
