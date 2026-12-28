# 職員（skoba/anlage#376、docs/design/oidc-login-plan.md 3 節）。ログインは外の ID 基盤（OIDC）で行い、
# Anlage が持つのは、職員 ID（uid。記録に書く）、表示名、役割、ID 基盤の発行者と利用者番号だけ。パスワードの列は作らない
class CreateStaffMembers < ActiveRecord::Migration[8.1]
  def change
    create_table :staff_members do |t|
      t.string :uid, null: false
      t.string :display_name, null: false
      t.string :role
      t.string :issuer, null: false
      t.string :subject, null: false
      t.boolean :active, null: false, default: true
      t.datetime :last_signed_in_at
      t.timestamps
    end
    add_index :staff_members, :uid, unique: true
    add_index :staff_members, %i[issuer subject], unique: true
  end
end
