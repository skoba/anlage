module Terminology
  # 用語サービスの口（計画書 3.1 節、skoba/anlage#323、R-20261129-10）: lookup・expand・validate_code。
  # 帳票・パスカード・FHIR の読み出しは、ここだけを呼ぶ（表を直接読まない）。
  # マスターを入れていないときは not_loaded（expand は空）。呼ぶ側は、いまの動きのままにできる
  module Operations
    # 病名・修飾語として引ける体系 → 種類。ICD-10 は病名の属性で、名称の表は入っていないので、ここに無い（not_supported）
    CONCEPT_SYSTEMS = {
      Systems::DISEASE_KEY_NUMBER => "disease", Systems::DISEASE_RECEIPT => "disease", Systems::DISEASE_EXCHANGE => "disease",
      Systems::MODIFIER_KEY_NUMBER => "modifier", Systems::MODIFIER_RECEIPT => "modifier", Systems::MODIFIER_EXCHANGE => "modifier"
    }.freeze
    DEFAULT_COUNT = 20
    MAX_COUNT = 100
    # 修飾語コードの範囲（仕様説明書「（２）修飾語マスター」項番 3）
    PREFIX_CODES = (1..7999)
    POSTFIX_CODES = (8000..8999)

    Lookup = Struct.new(:outcome, :kind, :display, :kana, :status, :version, :codings, :successor, :modifier_position, keyword_init: true) do
      def found? = outcome == :found
    end
    Expansion = Struct.new(:outcome, :contains, keyword_init: true)
    Validation = Struct.new(:result, :message, :display, keyword_init: true)

    module_function

    def lookup(system:, code:)
      kind = CONCEPT_SYSTEMS[system] or return Lookup.new(outcome: :not_supported, codings: [])
      code_system = CodeSystem.find_by(kind: kind) or return Lookup.new(outcome: :not_loaded, codings: [])
      concept = find(system, code) or return Lookup.new(outcome: :not_found, codings: [])

      Lookup.new(outcome: :found, kind: kind, display: concept.display, kana: concept.kana, status: concept.status, version: code_system.version,
                 codings: codings(concept), successor: successor(concept), modifier_position: modifier_position(concept))
    end

    # この値集合を、いま検索できるか（扱う値集合で、マスターが入っている）
    def searchable?(value_set)
      kind = CONCEPT_SYSTEMS[ValueSets::SYSTEMS[value_set]]
      kind.present? && CodeSystem.exists?(kind: kind)
    end

    def expand(value_set:, filter: nil, count: DEFAULT_COUNT)
      system = ValueSets::SYSTEMS[value_set]
      kind = CONCEPT_SYSTEMS[system] or return Expansion.new(outcome: :not_supported, contains: [])
      return Expansion.new(outcome: :not_loaded, contains: []) unless CodeSystem.exists?(kind: kind)

      Expansion.new(outcome: :found, contains: search(kind, system, Normalizer.call(filter), count.to_i.clamp(1, MAX_COUNT)))
    end

    def validate_code(value_set:, system:, code:, display: nil)
      expected = ValueSets::SYSTEMS[value_set]
      kind = CONCEPT_SYSTEMS[expected] or return Validation.new(result: false, message: "この値集合は扱っていない: #{value_set}")
      return Validation.new(result: false, message: "#{kind} のマスターが入っていない") unless CodeSystem.exists?(kind: kind)
      return Validation.new(result: false, message: "体系が値集合と違う（値集合の体系は #{expected}）") unless system == expected

      concept = find(system, code) or return Validation.new(result: false, message: "コード #{code} は #{system} に無い")
      if concept.status == "retired"
        to = concept.successor
        return Validation.new(result: false, display: concept.display, message: "廃止の病名。#{to ? "移行先は「#{to.display}」" : '移行先は無い'}")
      end
      if display.present? && display != concept.display
        return Validation.new(result: false, display: concept.display, message: "名称が違う（正しい名称は「#{concept.display}」）")
      end

      Validation.new(result: true, display: concept.display)
    end

    def find(system, code)
      Concept.joins(:codings).find_by(terminology_concept_codings: { system: system, code: code.to_s })
    end

    def codings(concept)
      concept.codings.order(:id).map do |coding|
        next { system: coding.system, code: coding.code } unless coding.system == Systems::ICD10

        # ICD-10 は、修飾語の無い病名の分類（G3。修飾語との組み合わせで変わることがある）
        { system: coding.system, code: coding.code, role: coding.role, basis: "base_disease" }
      end
    end

    def successor(concept)
      to = concept.successor or return
      key = to.codings.find_by(system: Systems::DISEASE_KEY_NUMBER)
      { system: Systems::DISEASE_KEY_NUMBER, code: key&.code, display: to.display }
    end

    def modifier_position(concept)
      return unless concept.kind == "modifier"

      number = concept.codings.find_by(system: Systems::MODIFIER_RECEIPT)&.code.to_i
      return "prefix" if PREFIX_CODES.cover?(number)

      "postfix" if POSTFIX_CODES.cover?(number)
    end

    # 前方一致（名称の頭、カナの頭）を先に、部分一致をあとに。廃止の病名は出さない。% と _ は文字として扱う
    def search(kind, system, filter, count)
      like = ActiveRecord::Base.sanitize_sql_like(filter)
      scope = Concept.where(kind: kind, status: "active").joins(:codings).where(terminology_concept_codings: { system: system })
                     .select("terminology_concepts.*, terminology_concept_codings.code AS value_set_code")
      prefix = scope.where("search_text LIKE ? ESCAPE '\\' OR search_text LIKE ? ESCAPE '\\'", "#{like}%", "% #{like}%").order(:id).limit(count).to_a
      rest = count - prefix.size
      partial = rest.positive? ? scope.where("search_text LIKE ? ESCAPE '\\'", "%#{like}%").where.not(id: prefix.map(&:id)).order(:id).limit(rest).to_a : []

      (prefix + partial).map do |concept|
        { system: system, code: concept.value_set_code, display: concept.display, standalone_forbidden: concept.standalone_forbidden }
      end
    end
  end
end
