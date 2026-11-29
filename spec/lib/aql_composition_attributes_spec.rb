require "rails_helper"

# skoba/anlage#333（openehr 2.11.0、openehr-ruby#156）。AQL は、COMPOSITION の language・territory・composer に届く。
# 2.10.0 までは `unsupported path attribute` で実行できなかった。値は、帳票の保存で入る既定値
# （`Opt::CompositionBuilder#build` が OpenehrRails.default_language などから入れる）。
# 記録は ProblemList.opt（CKM 由来の実物）を committer で入れる。
RSpec.describe "AQL が COMPOSITION の言語・地域・作成者に届く（openehr 2.11.0）" do
  let(:template) { Template.build_from_opt_xml(Rails.root.join("spec/fixtures/opt/ProblemList.opt").read).tap(&:save!) }

  before { Opt::RmCompositionCommitter.call(template, { "problem_diagnosis_at0002" => "狭心症" }) }

  it "帳票で保存した記録の言語・地域・作成者の名前を、AQL で引ける" do
    rows = OpenehrRails::Aql::Executor.execute(<<~AQL).rows
      SELECT c/language/code_string, c/territory/code_string, c/composer/name
      FROM EHR e CONTAINS COMPOSITION c CONTAINS EVALUATION ev[openEHR-EHR-EVALUATION.problem_diagnosis.v1]
    AQL

    expect(rows).to eq([ [ OpenehrRails.default_language, OpenehrRails.default_territory, OpenehrRails.default_composer_name ] ])
  end
end
