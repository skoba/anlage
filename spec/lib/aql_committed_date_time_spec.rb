require "rails_helper"

# skoba/anlage#320（openehr-rails 0.16.0、openehr-rails#92）。AQL は、記録の日時を、書かれたまま受け取る。
# 0.15.0 までは、保存した瞬間（UTC）で比べ、UTC の文字で返した。そのため、+09:00 で書いた 3 月 1 日 08:00 は、
# 日付だけの条件 `>= '2026-03-01'` に当たらなかった（UTC では 2 月 28 日。`docs/design/record-time-zone-plan.md` 3.3 節）。
# 記録は ProblemList.opt（CKM 由来の実物）を committer で入れる。記録日時は文字で渡す（書いたまま残る）。
RSpec.describe "AQL が日時を書かれたまま受け取る（openehr-rails 0.16.0）" do
  let(:template) { Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/ProblemList.opt").read).tap(&:save!) }

  before do
    Opt::RmCompositionCommitter.call(template, { "problem_diagnosis_at0002" => "東京" }, recorded_at: "2026-03-01T08:00:00+09:00")
    Opt::RmCompositionCommitter.call(template, { "problem_diagnosis_at0002" => "UTC" }, recorded_at: "2026-02-28T23:00:00Z")
  end

  def rows(where)
    OpenehrRails::Aql::Executor.execute(<<~AQL).rows
      SELECT ev/data[at0001]/items[at0002]/value/value, c/context/start_time/value
      FROM EHR e CONTAINS COMPOSITION c CONTAINS EVALUATION ev[openEHR-EHR-EVALUATION.problem_diagnosis.v1]
      WHERE #{where}
    AQL
  end

  it "+09:00 で書いた 3 月 1 日の記録は、日付だけの条件で 3 月 1 日に当たり、書いた文字のまま返る" do
    expect(rows(%(c/context/start_time >= "2026-03-01"))).to eq([ [ "東京", "2026-03-01T08:00:00+09:00" ] ])
  end

  it "Z で書いた 2 月 28 日の記録は、同じ瞬間の前後でも、日付の条件では 2 月 28 日のまま" do
    expect(rows(%(c/context/start_time < "2026-03-01"))).to eq([ [ "UTC", "2026-02-28T23:00:00Z" ] ])
  end
end
