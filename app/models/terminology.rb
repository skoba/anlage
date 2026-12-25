# 簡易の用語サービス（docs/design/terminology-service-plan.md、skoba/anlage#322〜#324、R-20261129-10）。
# 表は terminology_ で始まる。帳票・パスカード・FHIR の読み出しは、この名前空間の口（lookup・expand・validate_code）だけを使う
module Terminology
  def self.table_name_prefix = "terminology_"

  def self.lookup(...) = Operations.lookup(...)
  def self.expand(...) = Operations.expand(...)
  def self.searchable?(...) = Operations.searchable?(...)
  def self.validate_code(...) = Operations.validate_code(...)
end
