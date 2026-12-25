require "rails_helper"
require_relative "../support/disease_lookup"

# 用語サービスのマスターを入れる rake（skoba/anlage#322、計画書 4.1 節）。マスターのファイルは、運用者が自分で取る
RSpec.describe "rake terminology:load" do
  let(:fixtures) { Rails.root.join("spec/fixtures/terminology") }

  after { %w[KIND VERSION FILE RETIRED].each { ENV.delete(_1) } }

  def run_task(**env)
    env.each { |key, value| ENV[key.to_s] = value.to_s }
    Rake::Task["terminology:load"].reenable
    Rake::Task["terminology:load"].invoke
  end

  it "傷病名マスターと旧傷病名管理ファイルを入れ、入れた件数を出す" do
    expect { run_task(KIND: "disease", VERSION: "2026-06-01", FILE: fixtures.join("b_20260601_extract.txt"), RETIRED: fixtures.join("hb_20260601_extract.txt")) }
      .to output(/disease の版 2026-06-01 を入れた: 9 件（廃止 2 件）/).to_stdout
  end

  it "先に登録したテンプレートの、傷病名マスターを指す欄を、検索して選ぶ欄にする（skoba/anlage#369）" do
    template = lookup_template
    # 組み直しは OPT からなので、値集合を指した OPT が届くまでは、組み直しの呼び出しと出力だけを見る
    allow_any_instance_of(Template).to receive(:rebuild_web_template!)

    expect(template.fields.find { _1["name"] == "problem_diagnosis_at0002" }["input_kind"]).to eq("coded_free")
    expect { run_task(KIND: "disease", VERSION: "2026-06-01", FILE: fixtures.join("b_20260601_extract.txt")) }
      .to output(/jp_problem_list v1\.0\.0: problem_diagnosis_at0002 の入力を coded_lookup にした/).to_stdout
  end

  it "使い方が足りないときは、使い方を出して止まる" do
    expect { run_task(KIND: "disease") }.to raise_error(SystemExit).and output(/使い方: bin\/rails terminology:load/).to_stderr
  end
end
