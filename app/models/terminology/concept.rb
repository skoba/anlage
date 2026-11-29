module Terminology
  # マスターの 1 行（病名 1 つ、または修飾語 1 つ）。コードは codings に、体系とコードの組で持つ
  class Concept < ApplicationRecord
    belongs_to :code_system, class_name: "Terminology::CodeSystem"
    has_many :codings, class_name: "Terminology::ConceptCoding", dependent: :delete_all

    # 廃止の病名の移行先（傷病名コードでたどる。病名管理番号は、移行先の病名管理番号と同じことを spec で確かめている）
    def successor
      return if successor_receipt_code.blank?

      self.class.joins(:codings).find_by(kind: kind, terminology_concept_codings: { system: Systems::DISEASE_RECEIPT, code: successor_receipt_code })
    end
  end
end
