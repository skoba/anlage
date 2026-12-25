module Opt
  # フォーム入力の方針属性（skoba/anlage#33 裁定 A）。登録時に一度だけ導出して
  # web_template の field に `input_kind` として保存し、view／validator／builder は
  # これを読むだけで方針を再導出しない。rm_type はモデルの事実として保持する
  # （パスカード v1.2 の semantics.rm_type と整合）。
  #
  #   number       DV_QUANTITY／DV_COUNT
  #   select       DV_CODED_TEXT でローカル code_list あり
  #   coded_free   DV_CODED_TEXT だが code_list が空（外部値集合のみ）で DV_TEXT 代替あり
  #                → 自由記載を DV_TEXT で保存（OR 制約の正規の一方）
  #   coded_manual 同上で DV_TEXT 代替なし（コード化必須）→ 用語サービス未接続のため
  #                system／code の手入力を要求する。WP5（$lookup）接続後はこの導出だけを
  #                変える（docs/backlog.md 13 項）
  #   coded_lookup 値集合を用語サービスが引けるとき（扱う値集合で、マスターが入っている。skoba/anlage#369）。検索して選ぶ欄。
  #                選べば DV_CODED_TEXT、DV_TEXT 代替があれば自由記載も受ける。マスターをあとから入れたときは、
  #                terminology:load が導出し直す（Template.refresh_lookup_inputs!）
  #   date / time / datetime  DV_DATE／DV_TIME／DV_DATE_TIME（skoba/anlage#35: ネイティブ入力。
  #                datetime は date＋「時刻（任意）」の 2 入力で、ISO 部分精度のまま保存）
  #   text         それ以外
  module InputKind
    NUMBER_TYPES = %w[DV_QUANTITY DV_COUNT].freeze
    TEMPORAL_KINDS = { "DV_DATE" => "date", "DV_TIME" => "time", "DV_DATE_TIME" => "datetime" }.freeze

    module_function

    # 代替順位（skoba/anlage#37）: DV_QUANTITY → select 可能な DV_CODED_TEXT → DV_TEXT → coded_manual。
    # 主型（rm_type）に関わらず代替集合で決める。日付・時刻は主型どおり。
    def for(field, alternatives)
      rm_type = field["rm_type"]
      alternatives = Array(alternatives).presence || [ rm_type ]
      return "number" if (alternatives & NUMBER_TYPES).any?
      return TEMPORAL_KINDS.fetch(rm_type) if TEMPORAL_KINDS.key?(rm_type)
      return "select" if alternatives.include?("DV_CODED_TEXT") && Array(field["code_list"]).any?
      return "text" unless alternatives.include?("DV_CODED_TEXT")

      return "coded_lookup" if Terminology.searchable?(value_set(field))

      alternatives.include?("DV_TEXT") ? "coded_free" : "coded_manual"
    end

    # OPT の referenceSetUri の頭の `terminology:` を外した、値集合の URI
    def value_set(field) = field["value_set_uri"].to_s.delete_prefix("terminology:")

    def free_text?(field) = Array(field["rm_type_alternatives"]).include?("DV_TEXT")
  end
end
