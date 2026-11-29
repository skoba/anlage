require "rails_helper"

# 既知の制限 22（skoba/anlage#311、R-20261128-16 の 3）。AQL 照会に手で書く問いで、日時そのもの（DV_DATE_TIME）に
# `>=` を付けた条件が、openehr 2.9.0 では NoMethodError（undefined method 'magnitude' for an instance of String）になった
# （openehr-ruby#134。2.10.0 で直った）。記録は ProblemList.opt（CKM 由来の実物）を committer で入れる。
RSpec.describe "AQL の日時の条件（既知の制限 22）" do
  let(:template) { Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/ProblemList.opt").read).tap(&:save!) }

  before do
    Opt::RmCompositionCommitter.call(template, { "problem_diagnosis_at0002" => "月末" }, recorded_at: Time.utc(2026, 1, 31, 12, 0, 0))
    Opt::RmCompositionCommitter.call(template, { "problem_diagnosis_at0002" => "翌月" }, recorded_at: Time.utc(2026, 2, 1, 0, 0, 0))
  end

  def names(where)
    OpenehrRails::Aql::Executor.execute(<<~AQL).rows.map(&:first)
      SELECT ev/data[at0001]/items[at0002]/value/value
      FROM EHR e CONTAINS COMPOSITION c CONTAINS EVALUATION ev[openEHR-EHR-EVALUATION.problem_diagnosis.v1]
      WHERE #{where}
    AQL
  end

  it "日時そのものに >= と日時の文字を付けた条件で、その時刻からの記録だけが出る" do
    expect(names(%(c/context/start_time >= "2026-02-01T00:00:00Z"))).to eq(%w[翌月])
  end

  it "日付だけの文字とも比べられる" do
    expect(names(%(c/context/start_time < "2026-02-01"))).to eq(%w[月末])
  end
end
