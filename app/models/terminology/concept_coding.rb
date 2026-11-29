module Terminology
  # 体系とコードの組。role は ICD-10 の役割（icd10_1 基礎疾患、icd10_2 症状発現）。ほかは nil
  class ConceptCoding < ApplicationRecord
    belongs_to :concept, class_name: "Terminology::Concept"
  end
end
