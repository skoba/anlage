module Terminology
  # 値集合の URI（JP Core 1.2.0 の JP_Condition_Diagnosis と修飾語の拡張の binding。2026-11-29 に元の HTML で確かめた）。
  # どれも、同じ名前のコード体系の「すべてのコード」。SYSTEMS は値集合 → コード体系
  module ValueSets
    DISEASE_KEY_NUMBER = "http://medis.or.jp/ValueSet/master-disease-keyNumber".freeze
    DISEASE_EXCHANGE = "http://medis.or.jp/ValueSet/master-disease-exCode".freeze
    DISEASE_RECEIPT = "http://jpfhir.jp/fhir/core/mhlw/ValueSet/masterB-disease".freeze
    ICD10 = "http://jpfhir.jp/fhir/core/mhlw/ValueSet/ICD10-2013-full".freeze
    MODIFIER_KEY_NUMBER = "http://medis.or.jp/ValueSet/master-disease-modKeyNumber".freeze
    MODIFIER_EXCHANGE = "http://medis.or.jp/ValueSet/master-disease-modExCode".freeze
    MODIFIER_RECEIPT = "http://jpfhir.jp/fhir/core/mhlw/ValueSet/masterZ-disease-modifier".freeze

    SYSTEMS = {
      DISEASE_KEY_NUMBER => Systems::DISEASE_KEY_NUMBER, DISEASE_EXCHANGE => Systems::DISEASE_EXCHANGE,
      DISEASE_RECEIPT => Systems::DISEASE_RECEIPT, ICD10 => Systems::ICD10,
      MODIFIER_KEY_NUMBER => Systems::MODIFIER_KEY_NUMBER, MODIFIER_EXCHANGE => Systems::MODIFIER_EXCHANGE,
      MODIFIER_RECEIPT => Systems::MODIFIER_RECEIPT
    }.freeze
  end
end
