# 版を commit した人を ID でも残す（skoba/anlage#376 の段 3）。openehr-rails 0.18.0 の install generator の
# テンプレート（add_committer_ref_to_openehr_rm_contributions.rb、openehr-rails#151）と同じ内容。
# ID は職員の uid、namespace はその ID の出どころ。氏名は、これまでどおり committer_name に入る。
class AddCommitterRefToOpenehrRmContributions < ActiveRecord::Migration[8.1]
  def change
    add_column :openehr_rm_contributions, :committer_id, :string
    add_column :openehr_rm_contributions, :committer_namespace, :string
    add_index :openehr_rm_contributions, [ :committer_namespace, :committer_id ],
              name: "index_openehr_rm_contributions_on_committer"
  end
end
