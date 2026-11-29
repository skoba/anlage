module Terminology
  # レセプト電算処理システムの傷病名マスター（と旧傷病名管理ファイル）・修飾語マスターを入れる
  # （docs/design/terminology-service-plan.md 4 節、skoba/anlage#322、R-20261129-10）。
  #
  # 並びは「マスターファイル仕様説明書」（令和 8 年 11 月 12 日の版）の「（１）傷病名マスター」「（２）修飾語マスター」。
  # 配られているファイルは Windows-31J・CRLF・カンマ区切り（2026-11-29、令和 8 年 6 月 1 日の配布で実測）。
  # 先頭が `#` の行は読み飛ばす（fixture の出どころのコメント。配られているファイルの行は `"` で始まる）。
  # どの項目も `"` で囲まれ、項目の中に `"` は無い（同じ配布の 3 ファイル、38,106 行の全部で実測）。それに合わない行は FormatError
  # （csv は Ruby 4.0 の既定の gem ではなく、gem は足さない。R-20261129-10 の G6）。
  #
  # 全部の行を確かめてから、1 つのトランザクションで前の版と入れ替える。合わない行があれば、何も入れずに FormatError。
  # 名称とコードは書き換えない（行はそのまま raw に残す）。検索用にそろえた文字は search_text に足す
  class Loader
    class FormatError < StandardError; end

    LAYOUTS = {
      "disease" => { master_type: "B", fields: 46 },
      "modifier" => { master_type: "Z", fields: 19 }
    }.freeze
    NO_ABOLITION = "99999999".freeze
    BATCH = 1000
    ROW = /\A"[^"]*"(?:,"[^"]*")*\z/

    def self.call(...) = new(...).call

    def initialize(kind:, version:, path:, retired_path: nil)
      @kind = kind.to_s
      @layout = LAYOUTS.fetch(@kind) { raise ArgumentError, "kind は #{LAYOUTS.keys.join('・')} のどれか: #{kind.inspect}" }
      @version = version.to_s
      @paths = [ path, retired_path ].compact.map { Pathname(_1) }
    end

    def call
      files = @paths.map { |path| { path: path, rows: read(path) } }
      CodeSystem.transaction do
        remove_loaded_version
        code_system = CodeSystem.create!(kind: @kind, version: @version, loaded_at: Time.current, source_files: files.map { source_file(_1) })
        files.flat_map { _1[:rows] }.each_slice(BATCH) { |rows| insert(code_system, rows) }
        code_system
      end
    end

    private

    # 組 → 病名 → 版の順に消す（数万行を、行ごとの destroy にしない）
    def remove_loaded_version
      code_system = CodeSystem.find_by(kind: @kind) or return
      ConceptCoding.where(concept_id: code_system.concepts.select(:id)).delete_all
      code_system.concepts.delete_all
      code_system.delete
    end

    def read(path)
      text = File.binread(path).force_encoding(Encoding::Windows_31J)
      raise FormatError, "#{path.basename}: Windows-31J として読めない" unless text.valid_encoding?

      text.encode(Encoding::UTF_8).each_line.with_index(1).filter_map do |line, number|
        line = line.chomp
        next if line.empty? || line.start_with?("#")

        raise FormatError, "#{path.basename} の行 #{number}: 項目が `\"` で囲まれていない" unless line.match?(ROW)

        line.scan(/"([^"]*)"/).flatten.tap { |row| check!(path, number, row) }
      end
    end

    def check!(path, number, row)
      return if row.size == @layout[:fields] && row[1] == @layout[:master_type]

      raise FormatError, "#{path.basename} の行 #{number}: #{@kind} は、マスター種別 #{@layout[:master_type]}・項目 #{@layout[:fields]} 個。" \
                         "この行は、マスター種別 #{row[1].inspect}・項目 #{row.size} 個"
    end

    def source_file(file)
      { "name" => file[:path].basename.to_s, "sha256" => Digest::SHA256.file(file[:path]).hexdigest, "rows" => file[:rows].size }
    end

    # 数万行を 1 行ずつ create! にしない（全件で 10 分を超えた。2026-11-29 の実測）。BATCH 行ずつ、病名と組をまとめて入れる。
    # id はここで振る（RETURNING の並びを SQLite は約束しない。トランザクションの中で書けるのは 1 つだけ）
    def insert(code_system, rows)
      mapped = rows.map { |row| [ row, *(@kind == "disease" ? disease(row) : modifier(row)) ] }
      first_id = Concept.maximum(:id).to_i + 1
      ids = (first_id...(first_id + mapped.size)).to_a
      concepts = mapped.zip(ids).map do |(row, attributes, _codings), id|
        { id: id, code_system_id: code_system.id, kind: @kind, raw: row, short_display: nil, standalone_forbidden: false,
          listed_on: nil, changed_on: nil, abolished_on: nil, successor_receipt_code: nil, successor_key_number: nil, **attributes,
          search_text: [ attributes[:display], attributes[:kana] ].map { Normalizer.call(_1) }.join(" ") }
      end
      Concept.insert_all!(concepts)
      codings = mapped.zip(ids).flat_map do |(_row, _attributes, pairs), id|
        pairs.filter_map { |system, code, role| { concept_id: id, system: system, code: code, role: role } if code.present? }
      end
      ConceptCoding.insert_all!(codings) if codings.any?
    end

    # 傷病名マスター（項番は 1 から。配列は 0 から）
    def disease(row)
      receipt_code = row[2]
      attributes = {
        key_number: row[10].presence, display: row[5], short_display: row[7], kana: row[9],
        status: status(row[0], row[23]), standalone_forbidden: row[18] == "01",
        listed_on: date(row[21]), changed_on: date(row[22]), abolished_on: date(row[23]),
        successor_receipt_code: (row[3] if row[3].present? && row[3] != receipt_code), successor_key_number: row[37].presence
      }
      codings = [
        [ Systems::DISEASE_KEY_NUMBER, row[10] ], [ Systems::DISEASE_RECEIPT, receipt_code ], [ Systems::DISEASE_EXCHANGE, row[12] ],
        [ Systems::ICD10, row[15], "icd10_1" ], [ Systems::ICD10, row[16], "icd10_2" ]
      ]
      [ attributes, codings ]
    end

    # 修飾語マスター
    def modifier(row)
      attributes = {
        key_number: row[16].presence, display: row[6], kana: row[9], status: status(row[0], row[15]),
        listed_on: date(row[13]), changed_on: date(row[14]), abolished_on: date(row[15])
      }
      codings = [ [ Systems::MODIFIER_KEY_NUMBER, row[16] ], [ Systems::MODIFIER_RECEIPT, row[2] ], [ Systems::MODIFIER_EXCHANGE, row[17] ] ]
      [ attributes, codings ]
    end

    # 変更区分 9（廃止。旧管理ファイルへ移った）と 1（抹消）、廃止年月日のある行は「廃止」
    def status(change, abolished)
      %w[1 9].include?(change) || date(abolished) ? "retired" : "active"
    end

    def date(value)
      return if value.blank? || value == NO_ABOLITION

      Date.strptime(value, "%Y%m%d")
    end
  end
end
