module NlQuery
  # 何をどう引いたかの説明（docs/design/s4-nl-aql-plan.md 1 節の 7）。選択（SelectionParser の selection と同じ形）と、
  # カードの文言（ラベル、容器の名前、値集合の表示名、単位）と、組んだ AQL（QueryBuilder::Runner::Query の列）から、
  # 決まった形で組む。LLM には書かせない。入力に実行の結果が無いので、記録の中身は現れない。
  #
  # 引く範囲（アーキタイプと版）は、組んだ AQL の FROM から取る。版をまたぐときは、版ごとの AQL の分がすべて並ぶ。
  # テンプレートは、選んだ項目の出どころとして書く。引く範囲にテンプレートを書くのは、
  # 利用者が「引く記録のテンプレート」で絞ったときだけ（selection の templates。skoba/anlage#313、skoba/anlage#330）
  # 版をまたいで引くときは、版の対応の表（mappings）で同じとされている、ほかの版の項目を並べる（skoba/anlage#317）
  class Explanation
    # FROM の ENTRY（QueryBuilder::Builder が組む形: CONTAINS <RM 型> <変数>[<アーキタイプ ID>]）
    FROM_ENTRY = /CONTAINS \w+ \w+\[(openEHR-EHR-[^\]]+)\]/

    COMPARISONS = { ">=" => "以上", ">" => "より大きい", "<" => "未満", "<=" => "以下", "=" => "に等しい" }.freeze

    def self.build(selection, queries:, mappings: QueryBuilder::VersionMappings.default, corpus: nil)
      new(selection, queries, mappings, corpus).build
    end

    def initialize(selection, queries, mappings, corpus)
      @queries = Array(queries)
      @mappings = mappings
      @corpus = corpus
      @columns = Array(selection[:columns])
      @conditions = Array(selection[:conditions])
      @template_id = selection[:template_id]
      @templates = Array(selection[:templates])
      @across_versions = selection[:across_versions]
      @order = selection[:order]
    end

    def build
      sentences = [ "#{container}#{@columns.map { |card| quote(label(card)) }.join}を表示します。" ]
      sentences << "記録のテンプレートも表示します。" if @template_id
      sentences << "条件: #{@conditions.map { |condition| phrase(condition) }.join('、かつ、')}。" if @conditions.any?
      sentences << "#{quote(label(@order[:card]))}の#{@order[:direction].to_s == 'desc' ? '降順' : '昇順'}に並べます。" if @order
      sentences << "アーキタイプの版をまたいで引きます。" if @across_versions
      sentences << "引く範囲: アーキタイプ #{queried_archetype_ids.join('、')} を使った記録#{template_scope}" if queried_archetype_ids.any?
      sentences << "同じ項目とされているもの: #{same_items.join('、')}。" if @across_versions && same_items.any?
      sentences << "この項目の出どころ: テンプレート #{identities('template_id').join('、')}。"
      sentences.join
    end

    private

    # テンプレートで絞っているか（skoba/anlage#330）。絞るのは、利用者が画面で選んだときだけ
    def template_scope
      @templates.any? ? "のうち、テンプレート #{@templates.join('、')} の記録だけを引きます。" : "を、テンプレートを問わずに引きます。"
    end

    # 組んだ AQL が引くアーキタイプ（版つき）。AQL の FROM の行から取る
    def queried_archetype_ids
      @queried_archetype_ids ||= @queries.flat_map { |query| query.aql.to_s[/^FROM .*$/].to_s.scan(FROM_ENTRY).flatten }.uniq
    end

    # 版の対応の表（config/version_mappings.yml の、レビュー済みの行）で、選んだ項目と同じとされている、ほかの版の項目
    # （skoba/anlage#317）。組んだ AQL が引く版のものだけを並べる。対応の無い項目には、何も足さない
    def same_items
      @same_items ||= cards.uniq.flat_map do |card|
        siblings(card).map do |sibling|
          identity = sibling.fetch("identity")
          "#{quote(label(card))}と#{quote(label(sibling))}（#{identity['template_id']}、#{identity['archetype_id'].sub(/\AopenEHR-EHR-[A-Z_]+\./, '')}）"
        end
      end
    end

    def siblings(card)
      own = card.dig("identity", "archetype_id")
      others = Array(@mappings.archetype_ids(card)) & queried_archetype_ids - [ own ]
      return [] if others.empty?

      (@corpus || QueryBuilder::Corpus.active).cards.select do |candidate|
        identity = candidate.fetch("identity")
        others.include?(identity["archetype_id"]) && identity["at_code"] == card.dig("identity", "at_code")
      end
    end

    def cards
      @columns + @conditions.flat_map { |condition| condition.key?(:any) ? condition[:any].map { |member| member[:card] } : [ condition[:card] ] }
    end

    def identities(key)
      cards.map { |card| card.dig("identity", key) }.uniq
    end

    # 先頭の項目の、いちばん外側の容器（ENTRY）の名前
    def container
      name = @columns.first&.dig("semantics", "container_labels", 0, "text")
      name ? "#{quote(name)}の" : ""
    end

    def phrase(condition)
      return "（#{condition[:any].map { |member| phrase(member) }.join('、または、')}）" if condition.key?(:any)

      card = condition.fetch(:card)
      "#{quote(label(card))}が#{predicate(card, condition)}#{'（未記入を含む）' if condition[:include_missing]}"
    end

    def predicate(card, condition)
      operator = condition.fetch(:operator)
      value = condition[:value]
      case QueryBuilder::Builder.kind(card)
      when :number
        if operator == "OUTSIDE"
          " #{quantity(card, value[:low])} より低い、または #{quantity(card, value[:high])} より高い"
        else
          " #{quantity(card, value)} #{COMPARISONS.fetch(operator)}"
        end
      when :code then " #{any_of(Array(value).map { |code| "#{code_label(card, code)}（#{code}）" }, '、')}"
      when :date then " #{[ ("#{value[:from]} 以降" if value[:from].present?), ("#{value[:to]} より前" if value[:to].present?) ].compact.join('、')}"
      else text(operator, value)
      end
    end

    def text(operator, value)
      case operator
      when "MATCHES" then any_of(Array(value).map { |word| quote(word) }, "")
      when "CONTAINS" then "#{quote(value)}を含む"
      else "#{quote(value)}に一致"
      end
    end

    def any_of(items, separator)
      items.size > 1 ? "#{items.join(separator)}のいずれか" : items.first.to_s
    end

    def quantity(card, value)
      [ value, card.dig("constraints", "value", "units") ].compact.join(" ")
    end

    def code_label(card, code)
      QueryBuilder::Builder.code_list(card).find { |entry| entry["code"] == code }&.fetch("label", nil) || code
    end

    def label(card)
      card.dig("semantics", "labels", 0, "text") || card.dig("identity", "at_code")
    end

    def quote(text) = "「#{text}」"
  end
end
