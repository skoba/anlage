module Charts
  # 1 号用紙（様式第一号(一)の 1）の中段の行（skoba/anlage#365、docs/design/form1-disease-list-plan.md）。
  # 患者の記録（最新の版、削除済みを除く）の problem_diagnosis 1 つを 1 行にする。臨床のプロブレムリストと分けるため、
  # 転帰の CLUSTER を持つものと、その CLUSTER を持つテンプレートで書かれたものだけを出す。
  # 値は記録の canonical から直に読む（テンプレートが未登録の記録も出る）。at-code は config/chart_defaults.yml
  class Form1
    # started・ended は表示の文字（日付）。無ければ nil
    Disease = Data.define(:record, :name, :suspected, :started, :ended, :outcome, :occupational, :coverage)

    # deleted: 削除済みの記録の病名だけを返す（skoba/anlage#374。様式の表には出さず、別に見せる）
    def self.call(ehr, deleted: false) = new(ehr, deleted:).call

    # 病名登録の帳票に使えるテンプレート: 有効で、保存でき、転帰の CLUSTER を持つもの
    def self.registration_templates
      Template.active.order(:id).select { !_1.preview_only? && outcome_fields?(_1) }
    end

    def self.outcome_fields?(template)
      template.fields.any? { _1["archetype_id"] == defaults.dig("outcome", "archetype_id") }
    end

    def self.defaults = Rules.defaults.fetch("form1")

    def initialize(ehr, deleted: false)
      @ehr = ehr
      @deleted = deleted
      @problem = self.class.defaults.fetch("problem")
      @coverage = self.class.defaults.fetch("coverage")
      @outcome = self.class.defaults.fetch("outcome")
      # 置き換えられた版で書いた記録も、同じ template_id なので当たる
      @template_ids = self.class.registration_templates.map(&:template_id)
    end

    def call
      diseases = records.flat_map { |record| problems(record.to_canonical_hash["content"]).filter_map { disease(record, _1) } }
      # 日付の文字は ISO なので、文字の順が時の順。同じ日は登録の順
      diseases.each_with_index.sort_by { |disease, index| [ disease.started ? 0 : 1, disease.started.to_s, index ] }.map(&:first)
    end

    private

    def records
      latest = OpenehrRails::Rm::Composition.latest.where(ehr: @ehr).order(:id)
      @deleted ? latest.where.not(id: latest.not_deleted) : latest.not_deleted
    end

    def problems(items)
      Array(items).flat_map do |item|
        next problems(item["items"]) if item["_type"] == "SECTION"

        item["archetype_node_id"] == @problem["archetype_id"] ? [ item ] : []
      end
    end

    def disease(record, problem)
      items = Array(problem.dig("data", "items"))
      cluster = node(items, @outcome["archetype_id"])
      return unless cluster || @template_ids.include?(record.template_id)

      outcome_items = Array(cluster&.fetch("items", nil))
      Disease.new(record:, name: text(node(items, @problem["diagnosis"])),
                  suspected: code(node(items, @problem["certainty"])) == @problem["suspected"],
                  started: date(node(outcome_items, @outcome["started"])), ended: date(node(outcome_items, @outcome["ended"])),
                  outcome: label(node(outcome_items, @outcome["outcome"]), @outcome["labels"]), **coverage(node(items, @coverage["archetype_id"])))
    end

    # 職務（様式の語）と、適用保険の表示。名称は「適用する保険・公費」ごとに 1 つ
    def coverage(cluster)
      items = Array(cluster&.fetch("items", nil))
      names = items.select { _1["archetype_node_id"] == @coverage["applied"] }
                   .filter_map { |applied| text(node(Array(applied["items"]), @coverage["name"])) }.join("、").presence
      category = text(node(items, @coverage["category"]))
      { occupational: label(node(items, @coverage["occupational"]), @coverage["labels"]),
        coverage: category && names ? "#{category}（#{names}）" : category || names }
    end

    def node(items, node_id) = items.find { _1["archetype_node_id"] == node_id }

    def code(element) = element&.dig("value", "defining_code", "code_string")

    def text(element) = element&.dig("value", "value")

    # 様式の語があればそれ、無ければ記録の文字のまま
    def label(element, labels) = labels[code(element)] || text(element)

    # 日まで・月まで・年までの値は、書かれたまま。時刻のある値は、設定した時刻帯（Time.zone）の日付
    def date(element)
      value = element&.dig("value", "value")
      return value unless value&.include?("T")

      Time.zone.iso8601(value).strftime("%Y-%m-%d")
    rescue ArgumentError
      value
    end
  end
end
