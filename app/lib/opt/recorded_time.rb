module Opt
  # 記録の原本（canonical の Hash）の、記録した時刻（skoba/anlage#171）。最初の OBSERVATION の最初の EVENT の time。
  # 修正の版は、この時刻を引き継ぐ（測った時刻は、値を直しても変わらない）。修正できるかの判定（CompositionEditability）も、
  # この時刻で組み直して比べる。OBSERVATION の無い記録は nil。
  # 時刻は原本の書き方（オフセット）のまま返す（Time.iso8601）。組み直すと同じ文字列になる。
  module RecordedTime
    module_function

    def of(canonical_hash)
      value = first_event_time(canonical_hash.fetch("content", []))
      value && Time.iso8601(value)
    rescue ArgumentError
      nil
    end

    # 患者の画面の列（skoba/anlage#346、R-20261129-1）: 分かっているところまでを表し、補わない。
    # label は列の見出し（月まで・年までの値は、書かれた値のまま。それより細かい値は、Time.zone の日付）。
    # at は位置（並べ替えとグラフ）で、その値が表す範囲の、いちばん早い時点。時刻帯の無い値と、日までの値は、Time.zone で読む。
    # 読めない値（時までの値など）と、OBSERVATION の無い記録は nil（呼ぶ側は、記録の開始時刻を使う）
    Column = Data.define(:at, :label)
    YEAR_OR_MONTH = /\A(\d{4})(?:-(\d{2}))?\z/

    def column(canonical_hash)
      value = first_event_time(canonical_hash.fetch("content", []))
      return unless value

      partial = YEAR_OR_MONTH.match(value)
      return Column.new(at: Time.zone.local(partial[1].to_i, (partial[2] || 1).to_i), label: value) if partial

      at = Time.zone.iso8601(value)
      Column.new(at:, label: at.strftime("%Y-%m-%d"))
    rescue ArgumentError
      nil
    end

    def first_event_time(items)
      items.each do |item|
        next unless item.is_a?(Hash)

        found = item["_type"] == "SECTION" ? first_event_time(item.fetch("items", [])) : item.dig("data", "events", 0, "time", "value")
        return found if found
      end
      nil
    end
  end
end
