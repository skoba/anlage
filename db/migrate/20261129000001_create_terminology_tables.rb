# 簡易の用語サービスの表（docs/design/terminology-service-plan.md 4.4 節、skoba/anlage#322、R-20261129-10 の G6）。
# 1 行 = 1 つの種類（disease・modifier）の、いま入っている版。入れ直すと入れ替わる
class CreateTerminologyTables < ActiveRecord::Migration[8.1]
  def change
    create_table :terminology_code_systems do |t|
      t.string :kind, null: false
      t.string :version, null: false
      t.json :source_files, null: false
      t.datetime :loaded_at, null: false
      t.timestamps
    end
    add_index :terminology_code_systems, :kind, unique: true

    # 1 行 = マスターの 1 行。名称とコードは書き換えない（raw に読んだままの行）。search_text は検索のためにそろえた文字
    create_table :terminology_concepts do |t|
      t.references :code_system, null: false, foreign_key: { to_table: :terminology_code_systems }
      t.string :kind, null: false
      t.string :key_number
      t.string :display, null: false
      t.string :short_display
      t.string :kana
      t.string :search_text, null: false
      t.string :status, null: false
      t.boolean :standalone_forbidden, null: false, default: false
      t.date :listed_on
      t.date :changed_on
      t.date :abolished_on
      t.string :successor_receipt_code
      t.string :successor_key_number
      t.json :raw, null: false
    end
    add_index :terminology_concepts, %i[kind key_number]

    # 病名 1 つに、コード体系とコードの組をいくつも（病名管理番号・傷病名コード・病名交換用コード・ICD-10。ICD-11 も足せる）
    create_table :terminology_concept_codings do |t|
      t.references :concept, null: false, foreign_key: { to_table: :terminology_concepts }
      t.string :system, null: false
      t.string :code, null: false
      t.string :role
    end
    add_index :terminology_concept_codings, %i[system code]
  end
end
