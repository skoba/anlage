module Terminology
  # コード体系の URI。JP Core 1.2.0 の Condition（JP_Condition_Diagnosis）と、修飾語の拡張
  # （JP_Condition_DiseasePrefixModifier・JP_Condition_DiseasePostfixModifier）が使うもの（R-20261129-10 の G2。
  # https://jpfhir.jp/fhir/core/1.2.0/StructureDefinition-jp-condition-diagnosis.html ほか、2026-11-29 に読んだ）
  module Systems
    DISEASE_KEY_NUMBER = "http://medis.or.jp/CodeSystem/master-disease-keyNumber".freeze
    DISEASE_EXCHANGE = "http://medis.or.jp/CodeSystem/master-disease-exCode".freeze
    DISEASE_RECEIPT = "http://jpfhir.jp/fhir/core/mhlw/CodeSystem/masterB-disease".freeze
    ICD10 = "http://jpfhir.jp/fhir/core/mhlw/CodeSystem/ICD10-2013-full".freeze
    MODIFIER_KEY_NUMBER = "http://medis.or.jp/CodeSystem/master-disease-modKeyNumber".freeze
    MODIFIER_EXCHANGE = "http://medis.or.jp/CodeSystem/master-disease-modExCode".freeze
    MODIFIER_RECEIPT = "http://jpfhir.jp/fhir/core/mhlw/CodeSystem/masterZ-disease-modifier".freeze
  end
end
