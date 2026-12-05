require "rails_helper"

# skoba/anlage#333（openehr 2.12.0、openehr-ruby#168）。AQL のパスは、記録の context の other_context に入れる。
# 2.11.0 までは ExecutionError で、AQL 照会で実行できなかった。Anlage の帳票は other_context を書かないので、帳票で保存した
# 記録では空が返る（REST で other_context を入れた記録は、openehr-rails 0.17.0 から値が返る。spec/requests/openehr_other_context_spec.rb）。
# パスは ProblemList.opt（CKM 由来の実物）の other_context（ITEM_TREE at0006）。
RSpec.describe "AQL のパスが other_context に入る（openehr 2.12.0）" do
  let(:template) { Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/ProblemList.opt").read).tap(&:save!) }

  before { Opt::RmCompositionCommitter.call(template, { "problem_diagnosis_at0002" => "狭心症" }) }

  it "other_context へのパスは実行でき、other_context の無い記録では空の値が返る" do
    rows = OpenehrRails::Aql::Executor.execute(<<~AQL).rows
      SELECT ev/data[at0001]/items[at0002]/value/value, c/context/other_context[at0006]
      FROM EHR e CONTAINS COMPOSITION c CONTAINS EVALUATION ev[openEHR-EHR-EVALUATION.problem_diagnosis.v1]
    AQL

    expect(rows).to eq([ [ "狭心症", nil ] ])
  end
end
