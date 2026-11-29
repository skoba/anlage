module Terminology
  # 検索のために文字をそろえる（計画書 6 節）: NFKC（全角英数 → 半角、半角カナ → 全角）、ひらがな → カタカナ、英字は小文字
  module Normalizer
    module_function

    def call(text)
      text.to_s.unicode_normalize(:nfkc).tr("ぁ-ゖ", "ァ-ヶ").downcase
    end
  end
end
