# 汎用化候補（openehr-rails / openehr-ruby へ還流すべきもの）

anlage 固有ではなく gem 側に置くべきと気づいた汎用機能をここに記録する。
gem 本体は改変しない（anlage 内で進め、還流は別途相談・PR化する）。

## 1. XXE-safe な Nokogiri ParseOptions をデフォルトにする

- 対象: `openehr-ruby` の `OpenEHR::Parser::OPTParser#parse`
  (`lib/openehr/parser/opt_parser.rb:43`) および
  `XMLArchetypeParser` (`lib/openehr/parser/xml_archetype_parser.rb:33`)、
  それを継承する `openehr-rails` の `OpenehrRails::Opt::Parser#parse`
  (`lib/openehr_rails/opt/parser.rb:20`)。
- 現状: `Nokogiri::XML::Document.parse(source)` を `ParseOptions` 指定
  なしで呼んでいる。
- 提案: `Nokogiri::XML::ParseOptions::NONET | ...NOENT を明示的に無効化`
  したデフォルトを与える（外部ネットワーク遮断・外部実体の非解決を
  ライブラリ側で保証する）。信頼できない入力（Web経由のアップロード）
  をパースするあらゆるアプリで有効な防御になるため、個々のアプリ側
  アダプタで都度対策するより gem 側で保証する方が筋が良い。
- 還流先: openehr-ruby（低レベルパーサ）が本来の置き場所。
  openehr-rails 側は継承しているだけなので upstream 側が直れば自動的に
  恩恵を受ける。
- 暫定対応: anlage では独自の安全ラッパーで先にパースを検証してから
  gem の parse を呼ぶ（`docs/plans/opt-dropzone.md` Slice 2 参照）。
- **ステータス: Issue ドラフト済み**
  （`docs/upstream/issues/openehr-ruby--xxe-safe-default-parse-options.md`）。
  ドラフト作成時に実装を再確認したところ、実際の `Opt::SafeParser`
  (`app/lib/opt/safe_parser.rb`) は Nokogiri ParseOptions ラッパーではなく
  DOCTYPE宣言の正規表現による事前拒否だった（計画書 Slice 2 の記載とは
  実装手段が異なる。ドラフト側は実装に合わせて記述済み）。
  起票後リンク: [skoba/openehr-ruby#33](https://github.com/skoba/openehr-ruby/issues/33)

## 2. 「解釈方式」フォームレンダラ

- 背景: `OpenehrRails::Opt::FieldExtractor` はコード生成前提の
  スキャフォールドジェネレータのために作られたフラット構造抽出器だが、
  実際にはリクエストの都度計算されており、「解釈方式」のフォーム描画
  にもそのまま使える設計になっている
  (`lib/openehr_rails/opt/field_extractor.rb`)。
- 提案: anlage でこの出力から直接 `<input>` 要素を組み立てる薄い
  レンダラを実装した後、Stimulus/Turbo に依存しない「制約→HTML属性
  対応表」部分（DV_QUANTITY→number min/max/step 等のマッピングロジック
  そのもの）が汎用的に使えると分かれば、openehr-rails 側に
  `OpenehrRails::Opt::FormFieldPresenter`（仮）のようなヘルパーとして
  切り出すことを検討する。
- 還流先: openehr-rails（Railsのform_with/tag helperに依存する部分が
  あるため openehr-ruby ではなくこちら）。
- ステータス: 未着手。Phase 1 Slice 4 の実装後に汎用化可能かどうか
  判断する。
- **再評価トリガー**: Slice 4 のレンダラ実装後、制約→HTML属性マッピングの
  汎用性を判断してから可否決定。

## 3. テンプレートレジストリの複合ユニーク制約・checksum・versioning

- 背景: 現状の `openehr_templates` テーブル
  (`lib/generators/openehr/install/templates/migrations/create_openehr_templates.rb`)
  は `template_id` の単純unique制約のみで、同一template_idの
  再バージョン登録（同一IDでcontentが変わるケース）を想定していない。
  anlage の依頼仕様は `[template_id, version]` 複合indexと checksumに
  よる冪等アップロードを要求しており、これは openEHR CDR
  （EHRbase等）の標準的な要件でもある。
- 提案: `openehr:install` が生成するレジストリ migration 自体に
  `checksum` (unique), `version`, `status`
  (active/superseded) を標準搭載する（今は `version` カラムのみあり
  未使用）。
- 還流先: openehr-rails（`lib/generators/openehr/install/templates/`）。
- ステータス: 未着手。anlage の Slice 1 で実装した設計が実証できたら
  提案する。
- **再評価トリガー**: Slice 1 の冪等アップロードがデモ準備期間を通じ
  無事故で運用できたら Issue 化（10月目安）。

## 4. RM値オブジェクト組み立てヘルパーの共通化

- 背景: `OpenehrRails::Rm::RmObjectBuilder`
  (`lib/openehr_rails/rm/rm_object_builder.rb`) は `dv_text` /
  `dv_coded_text` / `code_phrase` / `terminology_id` / `dv_date_time` /
  `party_self` / `party_identified` という、openEHR RM の値オブジェクト
  を組み立てる小さなprivateヘルパー群を持つ。これは
  `openehr_rm_*` グラフ（コード生成・Storable経路）専用に書かれている
  ため、解釈方式の anlage 側 `Opt::CompositionBuilder`
  (`app/lib/opt/composition_builder.rb`) では**同じ内容を独自に複製**
  した（`OpenehrRails.default_language` 等の設定値・
  `TerminologyService` のバリデーション要件に合わせる必要があり、
  車輪の再発明を避けるには公開APIとして切り出されている必要があった）。
- 提案: これらのヘルパーを `OpenehrRails::Rm::ValueBuilders`
  （仮）のような、グラフに依存しないモジュールとして切り出し、
  `RmObjectBuilder` 側もそれを `include`/委譲する形にリファクタリング
  する。そうすれば「コード生成経路」「解釈経路」の両方が同じ実装を
  使える。
- 還流先: openehr-rails（`lib/openehr_rails/rm/`）。
- ステータス: 未着手。anlage の Slice 4 で実装が安定したら、
  重複している具体的なメソッド一覧とともに提案する。
- **再評価トリガー**: Slice 4 安定後、Opt::CompositionBuilder と
  RmObjectBuilder の重複メソッド一覧を添えて Issue 化。

## 5. RMJSONSerializer ⇔ CompositionFactory.create_from_json のラウンドトリップが壊れている

- 背景（実際に踏んだバグ）: `OpenEHR::Serializer::RMJSONSerializer`
  (`lib/openehr/serializer/rm_json_serializer.rb`) は対象オブジェクトの
  **全 instance variable を機械的にreflectionでシリアライズ**する汎用
  walkerである。`DvDateTime#value=`
  (`lib/openehr/rm/data_types/quantity/date_time.rb:213-224`) は
  `@value` に加えて `@timezone`（ISO8601DateTimeパース結果、
  `_type => "TIMEZONE"`）等の**派生ivar**もインスタンス変数として保持
  するため、これも一緒にシリアライズされてしまう。
- 一方 `OpenEHR::RM::CompositionFactory.create_from_json` →
  `Factory#params` → `Factory#build` は `_type` ごとに
  `class_eval("#{type}Factory")` で対応する `<Type>Factory` クラスを
  動的解決するが（`lib/openehr/rm/factory.rb:34`）、**`TimezoneFactory`
  というクラスは存在しない**。そのため
  `RMJSONSerializer` が吐いたJSON（`timezone` キー付き）を
  `CompositionFactory.create_from_json` に**そのまま**渡すと
  `NameError: uninitialized constant OpenEHR::RM::Factory::TimezoneFactory`
  で例外になる。書き込み専用（生成→保存のみ）の用途では気づかないが、
  保存したJSONを読み戻して再度RMオブジェクト化しようとした瞬間に発覚する。
- 影響: anlage の `Opt::CompositionReader`
  (`app/lib/opt/composition_reader.rb`) はこの理由で
  `CompositionFactory.create_from_json` を使わず、パース済みJSON Hash
  を直接（`_type`/`archetype_node_id`/`data`/`events`/`items`/`value`
  という既知の形で）走査する実装にした。
- 提案（どちらか、または両方）:
  1. `RMJSONSerializer` 側で、`_type` が無い/`Factory`側で受け皿の無い
     派生ivar（`timezone`, `year`, `month`, `day`, `hour`, `minute`,
     `second`, `fractional_second`, `magnitude_status` 等、`value` から
     再導出可能な内部キャッシュ）を除外する。
  2. `Factory` 側に `TimezoneFactory`
     （`OpenEHR::AssumedLibraryTypes::ISO8601DateTime::Timezone` 相当を
     組み立てる）を追加する。
  どちらの場合も「RMJSONSerializerで吐いたJSONをcreate_from_jsonで
  読み戻すラウンドトリップ」を最低1件、gem側のテストに追加すべき
  （現状これを検証するテストが無いために気づかれていないと見られる）。
- 還流先: openehr-ruby（`lib/openehr/serializer/rm_json_serializer.rb`
  と `lib/openehr/rm/factory.rb`）。
- ステータス: 未着手。まずは上記の再現手順（DvDateTimeを含む
  Compositionをbuild→RMJSONSerializerでserialize→
  CompositionFactory.create_from_jsonでparse、の3行で再現する）を
  Issueとして起票することを推奨。
- **ステータス: Issue ドラフト済み**
  （`docs/upstream/issues/openehr-ruby--rmjson-serializer-roundtrip-broken.md`）。
  再現スクリプトを実際に実行して確認: 落ちるのは `_type` 付きHash値の
  派生ivar（`timezone` → `TimezoneFactory` 不在で NameError）のみで、
  スカラーの派生ivar（`year`/`month`/`day`等）はコンストラクタに黙って
  無視され例外にはならない。上記本文の「一緒にシリアライズされてしまう」
  という記述は正しいが、「落ちる」原因はtimezoneのようなHash値ivarに
  限られる点をドラフト側で精密化した。
  起票後リンク: [skoba/openehr-ruby#32](https://github.com/skoba/openehr-ruby/issues/32)

## 6. OPTParser が用語バインディングを読まない／C_CODE_REFERENCE でパースが落ちる

- 背景: パスカードWP0調査（`docs/design/pathcards-wp0-exploration.md` 2.7節）で
  `OpenEHR::Parser::OPTParser` が `term_bindings` 要素を読まないことを確認済み。
  さらに2026-08-22、Archetype Designer が DV_CODED_TEXT の defining_code に
  外部ターミノロジー参照を付けると出力する `<children xsi:type="C_CODE_REFERENCE">`
  （`referenceSetUri` 保持。実例: `spec/fixtures/opt/ProblemList.opt:323-334` の
  `terminology:http://id.who.int/icd/release/11/mms`）で、**パース自体が
  `NoMethodError` で失敗する**ことを実OPTで確認した。
- 原因: `XMLConstraintParsing#children`
  (`lib/openehr/parser/xml_constraint_parsing.rb:68`) が
  `send child.attributes['type'].text.downcase, ...` と xsi:type 名を
  そのままメソッド名にディスパッチするが、`c_code_reference` ハンドラが
  存在しない（`c_code_phrase` はある）。
- 提案: (a) `c_code_reference` ハンドラを追加し referenceSetUri を保持した
  CCodePhrase相当（またはCCodeReference型）を返す。(b) `term_bindings` の
  パースを `archetype_terminology` に追加する。少なくとも(a)は未知のxsi:typeで
  クラッシュしない防御（未知型はC_COMPLEX_OBJECT扱いにフォールバック等）と
  合わせて入れる価値がある。
- 還流先: openehr-ruby（`lib/openehr/parser/xml_constraint_parsing.rb` /
  `opt_parser.rb`）。
- 暫定対応（Anlage側・2026-08-22人間承認の方針）: パスカード抽出器は
  `templates.source_xml` に保持しているOPT原文を独自に再解析し、
  `term_bindings`（実例: `spec/fixtures/opt/CardiologyEncounter.opt:1029-1035`
  のSNOMED-CT）と `referenceSetUri` の両形式を取得する。C_CODE_REFERENCE
  クラッシュへのAnlage側対処（Parser派生クラスへのハンドラ追加等）は
  **不要になった（2026-08-22、openehr 2.3.1 bumpで解消。上記(a)参照）**。
- ステータス: 未着手（Issue起票候補）。
- **ステータス: Issue ドラフト済み（2件に分割）**
  - (a) C_CODE_REFERENCE クラッシュ（bug）:
    `docs/upstream/issues/openehr-ruby--opt-parser-crash-on-c-code-reference.md`
    — 起票後リンク: [skoba/openehr-ruby#30](https://github.com/skoba/openehr-ruby/issues/30)
    — **解消済み（openehr 2.3.1、2026-08-22）**: `C_CODE_REFERENCE` は
      `CCodeReference`（`reference_set_uri`保持）として正規にパースされるように
      なった。未知のxsi:type全般もフォールバック（warn＋C_COMPLEX_OBJECT扱い）で
      落ちなくなった。Anlage側は`openehr`を2.3.1にbumpして確認済み
      （`spec/fixtures/opt/ProblemList.opt`が素のgemで試着室まで到達）
  - (b) term_bindings 未読（enhancement）:
    `docs/upstream/issues/openehr-ruby--opt-parser-ignores-term-bindings.md`
    — 起票後リンク: [skoba/openehr-ruby#31](https://github.com/skoba/openehr-ruby/issues/31)

## 7. FieldExtractor が埋め込みCLUSTERノードのラベルを宿主アーキタイプの用語から誤引きする

- 背景（実OPTで確認・2026-08-22）: `OpenehrRails::Opt::FieldExtractor` の
  `term_text(archetype_id, code)` はエントリ（宿主アーキタイプ）の
  component_terminology だけを見るため、エントリ内に埋め込まれた
  C_ARCHETYPE_ROOT（CLUSTER）配下ノードのat-codeが宿主側の同名codeに衝突
  すると、**宿主側のラベルを返す**。
- 実例: `spec/fixtures/opt/LabResultReport.opt` で
  `CLUSTER.laboratory_test_analyte.v1` の at0001「分析結果」（同OPT 621-623行）が、
  宿主 `OBSERVATION.laboratory_test_result.v1` の at0001「Event Series」
  （同 1038-1040行）として抽出される。at0024「分析名」（686-688行）は宿主側に
  同codeが無いためnil→code文字列にフォールバックする。
- 提案: フィールドが属する直近の C_ARCHETYPE_ROOT の archetype_id で
  component_terminology を引く（ノード→所属アーキタイプの対応を抽出時に
  保持する）。
- 還流先: openehr-rails（`lib/openehr_rails/opt/field_extractor.rb`）。
- 影響: Anlage側パスカード抽出器（WP2）は FieldExtractor に依存せず
  OPT全ノードを自前走査する予定のため、抽出器側では正しいterminology
  スコープ解決を最初から設計に入れる（本件が設計根拠）。
- ステータス: 未着手。
- **ステータス: upstream で対応済み（2026-08-22 確認、起票せず）**。
  `openehr-rails` ローカルチェックアウトのコミット
  `f9291d4`（"Fix: FieldExtractor resolved terminology labels using
  the wrong archetype scope", `Fixes #25`）で修正済みと判明した
  （GitHub `skoba/openehr-rails` Issue #25、バージョン 0.4.0→0.4.1）。
  起票用に作成していたドラフトはそのまま調査記録として保存:
  `docs/upstream/issues/openehr-rails--field-extractor-wrong-terminology-scope.md`
- **Issue / PR リンク**（`gh` で実在確認済み、2026-08-22）:
  Issue [skoba/openehr-rails#25](https://github.com/skoba/openehr-rails/issues/25)
  （CLOSED） / PR [skoba/openehr-rails#26](https://github.com/skoba/openehr-rails/pull/26)
  （MERGED, `31675057590705faea1bbab3917ce1dc3c59ada6`）。
  修正設計文書は PR 本文が指す `docs/design/fix-terminology-scope-plan.md`
  （openehr-rails リポジトリ側）。
- **Anlage側の撤去対象workaroundについて**: 撤去すべきworkaroundは
  無い。WP2のパスカード抽出器が `FieldExtractor` に依存せず OPT
  全ノードを自前走査する設計は、本件の回避策としてではなく
  `term_bindings`/`referenceSetUri` 取得（台帳 #6b）等、
  `FieldExtractor` では原理的に取得できない情報を得るための独立した
  設計判断であり、その根拠は本件解消後も残存する。
  （冒頭に RESOLVED UPSTREAM 注記あり）。

## 8. `Archetype::ConstraintModel::CObject#path`が埋め込みC_ARCHETYPE_ROOT自身のnode_idブラケットを欠落させる

- 背景（2026-08-23、WP2 TODO 2着手前の実測で発見）: `spec/fixtures/opt/LabResultReport.opt`
  をパースし、`each_constraint_node`と同じ走査で全ノードの`.path`を実測すると、
  埋め込み`CArchetypeRoot`（`laboratory_test_analyte.v1`、node_id=`at0000`）自身の
  `.path`が`/content/data[at0001]/events[at0002]/data[at0003]/items`（末尾に
  `[at0000]`ブラケットが無い）となり、以降の子孫ノードすべてがこの欠落した
  pathを`parent_path`として継承する（実測: `items/items[at0001]`のように、本来
  `items[at0000]/items[at0001]`になるべき箇所で`[at0000]`が消える）。トップレベルの
  `/content`セグメントも同様にarchetype_idブラケットを持たない（`/content[archetype_id]`
  ではなく`/content`）。
- 原因（推定、未確定）: `CObject#path`（`lib/openehr/am/archetype/constraint_model.rb:126-128`）は
  `@path || calculate_path`というメモ化パターンで、一度計算されると`@path`に
  キャッシュされ再計算されない。`calculate_path`（同:158-169）は`node_id`を
  参照するが、OPTParser側でXML属性の読み込み順序によっては`path`アクセサが
  `node_id=`設定前に一度呼ばれてキャッシュが確定してしまう可能性がある
  （実装コード上の確証は未取得。再現手順は上記の実測スクリプトのみ）。
- 影響範囲: `Archetype#physical_paths`/`#logical_paths`（公開API、
  `lib/openehr/am/archetype.rb:128-135`）も内部で`node.path`を呼ぶため、
  同じ欠落を引き継ぐ。
- Anlage側の対応: WP2パスカード抽出器はこの`.path`を使わず、
  `openehr-rails/lib/openehr_rails/opt/field_extractor.rb:129-135`と同じ
  「`rm_attribute_name` + node_idがあれば`[atNNNN]`」を自前で連結する方式を
  採用する（`docs/design/wp2-plan.md` 1.2節）。FieldExtractorが`.path`を
  使わず独自にpath構築している理由も、恐らく本件と同種の問題を避けるため
  と推測される（未確認）。
- ステータス: 未着手（Issue起票候補）。再現手順の精密化（`node_id=`設定順序の
  実コード確認）が必要。

## 9. `OpenehrRails::Rm::GraphBuilder`がENTRY階層の正当なRM属性（language/encoding/subject等）でクラッシュする

- 背景（2026-08-23、`skoba/anlage#5`のPlan A実装で発見）: `OpenEHR::Serializer::RMJSONSerializer`
  が生成する正規canonical JSONでは、ENTRY（OBSERVATION等）のhashに
  `language`/`encoding`/`subject`（RM仕様上ENTRYが正当に持つ属性。
  `class Entry < CareEntry`の一部）が含まれる。しかし
  `OpenehrRails::Rm::GraphBuilder::RESERVED_KEYS`
  （`lib/openehr_rails/rm/graph_builder.rb:9-10`）は
  `%w[_type archetype_node_id archetype_details name uid feeder_audit links]`
  のみを構造走査から除外し、`language`/`encoding`/`subject`は含まない。
  結果、`build_children`（同ファイル63-77行目）がこれらをHash値として
  誤って子ノードと解釈し、`build_node`→`TypeMap.node_class_for('CODE_PHRASE')`
  で`ArgumentError: unknown RM node type "CODE_PHRASE"`となり全体が失敗する
  （`subject`側は`PARTY_SELF`等、同様に失敗し得る）。
- 再現: `Opt::CompositionBuilder`（Anlage側、`archetype_details`欠落は
  別件・8項ではなく`skoba/anlage#9`で追跡）の出力を
  `RMJSONSerializer`でシリアライズし、`OpenehrRails::Rm::CompositionCommitter.commit`
  へそのまま渡すと再現する（`spec/demo/support/height_seed.rb`が実装した
  回避策＝該当キーを事前削除、で解消することを実測確認済み）。
- 影響範囲: `GraphBuilder`は「`Storable#to_rm_composition`が出力する形」を
  主な入力契約として設計されている（クラスコメント参照）。Storable経由の
  ENTRYはlanguage/encoding/subjectを設定しない実装（`app/lib/opt/
  composition_builder.rb`とは異なる作り）である可能性があり、その場合
  gem内では従来顕在化しなかった可能性がある（未確認）。`RMJSONSerializer`
  の出力を`GraphBuilder`へ渡す経路（REST API等、`CompositionCommitter`の
  `owner: nil`分岐が示唆する用途）全般に影響し得る。
- Anlage側の対応: `spec/demo/support/height_seed.rb`で該当キーを
  `CompositionCommitter.commit`呼び出し前に削除する回避策を実装済み
  （`skoba/anlage#5`）。恒久対応はgem側`RESERVED_KEYS`の拡張、または
  `build_children`をRM属性のホワイトリスト方式に変える設計変更が
  考えられる。
- ステータス: 未着手（Issue起票候補）。

## 10. AQLパス解決の`ALLOWED_TERMINAL_HOPS`制限により`defining_code`/`code_string`へ到達不能

- 背景（2026-08-23、`skoba/anlage#5` Q2実装で発見）: `openehr` gemのAQLパス評価器
  （`lib/openehr/aql/engine/path_evaluator.rb:23`）は、Pathable宣言されていない
  値（DV_CODED_TEXT等）への終端ホップを`ALLOWED_TERMINAL_HOPS = %w[magnitude name value]`
  （同ファイル23行目）のみに限定している。ファイル冒頭のクラスコメントには
  「Expand only when a real query needs another one」（実クエリが必要とするまで
  拡張しない）と明記されており、意図的なスコープ限定と判断できる。
  この結果、DV_CODED_TEXTの`defining_code`（さらにその`code_string`）へ辿る
  パスは`navigate_terminal`（同78-84行目）で`unsupported path attribute`の
  `OpenehrRails::Aql::UnsupportedFeature`になり、**コード値そのものによる
  WHERE絞り込みができない**（表示ラベル値=`.../value/value`のみ照会可能）。
- 到達不能だった実クエリ原文（`skoba/anlage#5` Q2、`docs/demo/aql-queries.md`
  2節参照）:
  ```
  SELECT c/uid/value AS composition_uid,
         o/data[at0001]/items[at0073]/value/defining_code/code_string AS diagnosis_code
  FROM EHR e CONTAINS COMPOSITION c
       CONTAINS EVALUATION o[openEHR-EHR-EVALUATION.problem_diagnosis.v1]
  WHERE o/data[at0001]/items[at0073]/value/defining_code/code_string
        MATCHES {"at0074", "at0075"}
  ```
- 実測したエラー: `OpenehrRails::Aql::UnsupportedFeature: unsupported path
  attribute "defining_code" on a OpenEHR::RM::DataTypes::Text::DvCodedText`
  （`docs/reports/demo-queries-log.md` R4に実行ログの要約あり）
- 回避に使った代替パス: `value/defining_code/code_string`→`value/value`
  （DvCodedTextの表示ラベル自体でのMATCHES。`docs/demo/aql-queries.md` 2節の
  採用形。コードではなくラベル文字列での一致になる点を明記済み）
- ステータス: 未着手（Issue起票候補。意図的スコープ限定である可能性が高く、
  起票する場合はenhancement扱いが妥当）。

## 11. AQLパス解決で`events/time`へ到達不能（イベント時刻での期間WHERE不可）

- 背景（2026-08-23、`skoba/anlage#5` Q4実装で発見）: `openehr` gemの
  `OpenEHR::RM::DataStructures::History::Event`系クラス
  （`lib/openehr/rm/data_structures/history.rb:21`）は`path_attribute :events,
  :summary`のみを宣言しており、`time`はPathable経路として宣言されていない。
  また`time`は10項の`ALLOWED_TERMINAL_HOPS`（`magnitude`/`name`/`value`）にも
  含まれないため、`navigate_terminal`でも拒否される。結果、**OBSERVATIONの
  イベント時刻（測定日時）を使った期間WHERE絞り込みが現行AQLエンジンでは
  一切実行できない**（10項と異なり、代替の終端ホップも存在しない——`time`
  自体がPathable/terminal両経路から漏れている）。
- 到達不能だった実クエリ原文（`skoba/anlage#5` Q4、`docs/demo/aql-queries.md`
  4節参照）:
  ```
  SELECT o/data[at0001]/events[at0002]/data[at0003]/items[at0004]/value/magnitude AS height,
         o/data[at0001]/events[at0002]/time/value AS measured_at
  FROM EHR e CONTAINS COMPOSITION c
       CONTAINS OBSERVATION o[openEHR-EHR-OBSERVATION.height.v2]
  WHERE o/data[at0001]/events[at0002]/time/value >= "2026-01-01T00:00:00"
    AND o/data[at0001]/events[at0002]/time/value < "2026-07-01T00:00:00"
  ```
- 実測したエラー: `OpenehrRails::Aql::UnsupportedFeature: unsupported path
  attribute "time" on a OpenEHR::RM::DataStructures::History::PointEvent`
  （`docs/reports/demo-queries-log.md` R4に実行ログの要約あり）
- 回避に使った代替パス: OBSERVATIONのイベント時刻という切り口自体を諦め、
  `ProblemList.opt`のELEMENT値として保持されるDV_DATE_TIMEフィールド
  （at0003「臨床的に認識された日時」、`.../value`経由で到達可能）へクエリの
  対象そのものを差し替えた（`docs/demo/aql-queries.md` 4節の採用形）。
  ISO8601文字列同士の辞書順比較に依存する点も同節に注記済み。
- ステータス: 未着手（Issue起票候補。10項より制約が強く——代替ホップが
  存在しない——優先度は10項より高いと判断）。

## 12. `rm_version`の情報源がOPT/gem設定に存在しない

- 背景（2026-08-23、`skoba/anlage#9`実装で発見）: `OpenEHR::RM::Common::Archetyped::Archetyped`
  （gem`openehr-2.3.1` `lib/openehr/rm/common/archetyped.rb:201-222`）は
  `rm_version`を必須属性として要求する（nil/空文字で`ArgumentError`）が、
  OPTのXMLにはRMバージョンを表す要素が無く、`Template#web_template`
  （Anlage側、`app/models/template.rb`）にもgem`FieldExtractor`出力
  （`field_extractor.rb:105-121`）にも`rm_version`相当のキーは存在しない
  （実測確認: `docs/reports/issue9-log.md` R1）。
- gem全体を横断すると`"1.0.4"`が唯一の実測リテラル値として使われている
  （`storable.rb:93,145`、`canonical_serializer.rb:41`のフォールバック、
  `graph_builder.rb:33`の`details['rm_version'] || '1.0.4'`、
  `db/schema.rb:51`の`openehr_rm_compositions.rm_version`列デフォルト値）。
  つまりgem側もこの値を「どこかから供給されるもの」としてではなく
  ハードコードされたデフォルトとして扱っている。
- 本来はgemがOPT（またはテンプレート設定）からRMバージョンを供給すべき値の
  可能性がある——現行OPT仕様がRMバージョンを表現しない以上、gem側で
  「サポート対象RM version」を明示的な設定値として持つ設計の方が、
  各消費側（Anlage含む）でのリテラル値の重複を避けられる。
- Anlage側の対応: `Opt::CompositionBuilder::RM_VERSION = "1.0.4"`として
  定数化し、出所コメントを付して使用する（`skoba/anlage#9`）。
- ステータス: 未着手（Issue起票候補。既存の複数箇所のハードコードを
  gem側の一設定点に統合する提案として起票する場合はenhancement扱いが妥当）。

## 13. `ArchetypeID`が`RMJSONSerializer`経由で`"value"`キーを持たずに往復する

- 背景（2026-08-23、`skoba/anlage#9`実装中にCodexが発見・Claude Codeが
  独立実測で再現確認。詳細実測ログ: `docs/reports/issue9-log.md` R2）:
  `ArchetypeID#value=`（gem`openehr-2.4.1`の`lib/openehr/rm/support/identification.rb:70-81`）は
  ドット区切りのarchetype-id文字列を`rm_originator`/`rm_name`/`rm_entity`/
  `concept_name`/`specialisation`/`version_id`の6ivarへ分解するのみで、
  `@value`を一切設定しない。`ArchetypeID#value`（同`:95-98`）はこれらの
  構成要素から都度文字列を再構築する計算プロパティであり、`ObjectID`の
  `attr_reader :value`をオーバーライドしている。
- 一方`RMJSONSerializer`（`lib/openehr/serializer/rm_json_serializer.rb:53-61`）は
  `instance_variables`を機械的にダンプする汎用リフレクション実装であり、
  メソッド呼び出し（`.value`）を経由しない。したがって`ArchetypeID`インスタンスを
  シリアライズすると`{"_type":"ARCHETYPE_ID","rm_originator":"openEHR",...}`と
  なり`"value"`キーが存在しない（他の`ObjectID`サブクラス、例えば`TemplateID`は
  `{"_type":"TEMPLATE_ID","value":"..."}`という一貫した形になる。実測確認済み）。
- 影響: `hash.dig('archetype_id', 'value')`のような読み取り契約を持つ消費側
  （`OpenehrRails::Rm::GraphBuilder#build_node`が実例）が、正しく構築された
  `ArchetypeID`から`nil`を読み、下流のバリデーション失敗（`Archetype can't
  be blank`）を引き起こす。
- Anlage側の対応: シム（`ObjectID`直接使用等）は不採用と裁定（2026-08-23）。
  根本原因はgem側の構造的不整合であるため、openehr-ruby側で修正し`2.4.2`として
  出荷する方針。`skoba/anlage#9`の実装は`2.4.2` bump後、シム無しで再開する
  （保留中の実装コードは破棄済み）。
- 起票: **openehr-ruby側で実施・解消済み**。初報`skoba/openehr-ruby#45`
  （<https://github.com/skoba/openehr-ruby/issues/45>、クローズ済み）→
  修正`skoba/openehr-ruby#46`「RMJSONSerializer omits the canonical value
  key for ArchetypeID and TerminologyID」（クローズ済み、`v2.4.2`でリリース。
  `History.txt`「=== 2.4.2」節参照。`TerminologyID`も同種の欠落として
  併せて修正されたことが判明——本13項の指摘範囲を上回る対応）。
- 実測確認（2026-08-23、Anlage側`openehr 2.4.2`へbump後）:
  ```ruby
  aid = OpenEHR::RM::Support::Identification::ArchetypeID.new(value: "openEHR-EHR-OBSERVATION.height.v2")
  OpenEHR::Serializer::RMJSONSerializer.new(aid).serialize
  # => {"_type":"ARCHETYPE_ID","value":"openEHR-EHR-OBSERVATION.height.v2"}
  ```
  `"value"`キーが正しく出力されることを確認済み（`docs/reports/issue9-log.md` R4）。
- ステータス: **解消済み**（`openehr 2.4.2`。`skoba/anlage#9`は本項の解消を
  受けて再開済み）。

## 14. openehr-railsインストーラテンプレート2ファイルがno_space配列書式でrubocop-rails-omakase（space）違反

- 背景（2026-08-24、`skoba/anlage#16`のCI修復作業中に発見）: gem`openehr-rails`の
  `lib/generators/openehr/install/templates/migrations/create_openehr_rm_storage.rb`・
  `create_openehr_rm_versioning.rb`は、`add_index`の配列引数をno_space書式
  （`[:a, :b]`）で記述している。一方`rubocop-rails-omakase`の
  `Layout/SpaceInsideArrayLiteralBrackets`は`EnforcedStyle: space`（スペース必須）
  がデフォルトであり、これらのテンプレートが利用者リポジトリへ素通しコピーされると
  lint違反を誘発する（実測: `docs/reports/ci-fix-log.md` R3）。
- 影響: Anlageで実際に12件のオフェンスとして顕在化し、CIのlintジョブが常時failure
  になっていた。Anlage側で該当ファイルを手直ししても、gemの再インストール・
  アップグレード時に同テンプレートが再生成されれば同じ書式で上書きされ再発する。
- Anlage側の対応: `.rubocop.yml`本体へ理由コメント付きの恒久Excludeを設定
  （`.rubocop_todo.yml`の段階的縮小対象ではなく、意図的な永続除外）。
- 恒久解消策: gem側でインストーラテンプレートの配列書式を`rubocop-rails-omakase`
  準拠（space書式）に修正すれば、下流（Anlage含む）でのExcludeが不要になる。
- 起票: 未着手（openehr-rails第2巡で起票予定）。
- ステータス: 未着手（Issue起票候補）。

## 15. `OpenehrRails::Rm::RmObjectBuilder::TYPE_CLASSES` に SECTION／INSTRUCTION／ACTIVITY が無く、1 件でも含む Composition が store 全体の AQL を壊す

- 発見日: 2026-09-25（jp_referral v0.1 の到達性試し打ち、`docs/reports/referral-intake-log.md` R6）
- 対象: openehr-rails 0.7.0 `lib/openehr_rails/rm/rm_object_builder.rb:14-25`（`TYPE_CLASSES` は OBSERVATION／EVALUATION／ADMIN_ENTRY／HISTORY／POINT_EVENT／INTERVAL_EVENT／ITEM_TREE／ITEM_LIST／CLUSTER／ELEMENT のみ）、同 `:130`（`klass.new(attrs)`）
- 実測: `GraphBuilder`／`CompositionCommitter.commit` は SECTION・INSTRUCTION・ACTIVITY ノードを **受理して永続化する**（`TypeMap::NODE_TYPES` には揃っている。`infer_type` も `activities`→ACTIVITY を持つ）が、読み出し側 `Composition#to_rm` → `RmObjectBuilder#build_node` が `TYPE_CLASSES[node.rm_type]` で nil を引き `NoMethodError: undefined method 'new' for nil`。AQL の `Dataset` は store の全 Composition を `to_rm` で実体化する（openehr 2.4.3 `lib/openehr/aql/engine/dataset.rb:105`）ため、**該当 Composition が 1 件あるだけで、無関係なテンプレートへのクエリも含め全 AQL が失敗する**（変種 2〜4 で再現。purge 後に復旧）
- 含意: SECTION 入れ子（referral_details.v0）や INSTRUCTION（service_request）を持つテンプレートは、現行 gem では RM グラフに入れてはならない（入れると demo 経路の AQL 4 件も落ちる）。`#23` (4) の統合 spec は本項の解消が前提
- 提案: `TYPE_CLASSES` に `SECTION`→`OpenEHR::RM::Composition::Content::Navigation::Section`、`INSTRUCTION`→`...Entry::Instruction`、`ACTIVITY`→`...Entry::Activity`（+ ACTION）を追加し、`build_node` に SECTION.items／INSTRUCTION.activities・protocol／ACTIVITY.description の組み立てを足す。書き込みと読み出しの型集合を一致させる（`TypeMap::NODE_TYPES` を単一の真実にする）。少なくとも未知型は `to_rm` で明示エラー（Composition 単位で skip）にし、store 全体を巻き込まない
- 還流先: openehr-rails
- ステータス: **解消（0.8.0、rails #45。2026-10-20 Anlage で lock bump・実測: jp_referral 構造骨格の `CONTAINS INSTRUCTION ... AND EVALUATION` が束縛まで通る。後続の阻害は 24 項）**。以下は 0.7.1 時点の記録: **緩和済み（0.7.1、rails #44）／読み戻しは rails #45 待ち**。0.7.1 は該当 Composition を warn（`openehr-rails AQL: skipping composition uid=…`）付きで skip し、store の他の Composition へのクエリは通る（`docs/reports/fsh-log.md` R9 で実測）。SECTION／INSTRUCTION／ACTIVITY の `to_rm` は #45（次 minor）。再現手順: R6 の手写像 canonical JSON を `CompositionCommitter.commit` → 任意の AQL

## 16. `CompositionCommitter`／`GraphBuilder` が canonical JSON の `context`（EVENT_CONTEXT）を永続化しない

- 発見日: 2026-09-25（同上 R6 変種 1）
- 対象: openehr-rails 0.7.0 `lib/openehr_rails/rm/composition_committer.rb:12-21,39`（`context_start_time:` は **呼び出し側の kwarg** としてのみ受け取り、`canonical_hash["context"]` からは導出しない）、`rm_object_builder.rb:61-67`（`build_event_context` は `context_start_time` がある時だけ `start_time` と固定 `setting('other')` の EventContext を返す。`other_context` は再構築されない）
- 実測: `context.start_time` 入りの canonical JSON を `commit(hash, uid:, owner: nil)` すると `context_start_time` 列は nil。AQL `SELECT c/context/start_time/value` は **例外なく 1 行返すが値は nil**、`WHERE c/context/start_time/value > '2026-01-01'` は 0 行。`c/context/setting/value` も nil。→ context 系パスは path 評価器（openehr）には到達するが、rails 側で値が失われている（`docs/upstream-candidates.md` 10・11 項の「エンジン到達性」とは別層の欠落）
- Anlage 側: `Opt::CompositionBuilder` は EventContext を作らず、`Opt::RmCompositionCommitter` も `context_start_time:` を渡していない（`app/lib/opt/rm_composition_committer.rb:27`）。紹介日（契約 No.6 = context/start_time）で引く AQL は、gem 側の導出と Anlage 側の受け渡しの両方が要る
- 提案: `CompositionCommitter` が `hash.dig("context","start_time","value")` を既定値に使う。`other_context` の ITEM_TREE を `context` 属性配下のノードとして永続化・再構築する（患者 CLUSTER を other_context に置く v0.2 案の前提）
- 還流先: openehr-rails
- ステータス: **観察ログ**（起票候補）

## 17. `OpenehrRails::Opt::FieldExtractor` が INSTRUCTION の activities／protocol を辿らず 0 フィールドになり、`FshGenerator` の skip-and-report も発火しない

- 発見日: 2026-09-25（R4 4・6 節）
- 対象: openehr-rails 0.7.0 `FieldExtractor#entries`（jp_referral の service_request entry: `fields=0`。activities[at0001]/description[at0009] の ELEMENT at0121／at0062／at0150、protocol[at0008] の at0010／at0011 と埋め込み CLUSTER 群が抽出されない）
- 影響（実測）:
  - Anlage のフォーム: service_request が空 entry（`web_template` 5 entries／4 fields）。CLUSTER ルート 9 本（organisation・person・address・electronic_communication）はフォームに一切現れない
  - `FshGenerator`／`ProfileGenerator`: leaf_count 0 のため 0.7.0 の skip 規則（「葉が 2 つ以上・component の無い資源・写像表に行なし」）に **掛からず**、`ServiceRequest` プロファイルが `component` slicing ヘッダ付きで生成される → Sushi で `No element found at path component` ×3・`code.coding.*` ×2 の 5 エラー（`docs/reports/fsh-log.md` R7 の #33 型と同種）。想定していた「skip-and-report に載る」は起きない
  - 併せて: 単葉 EVALUATION（clinical_synopsis）は `Condition` に `value[x]` 規則で 2 エラー（rails `#38`、0.7.1 未リリース）。problem_diagnosis の at0002 が **DV_TEXT** の場合 `Condition.code only string` で 1 エラー（ProblemList.opt は DV_CODED_TEXT なので顕在化しなかった。写像表が text 葉 → CodeableConcept を扱っていない）
- 提案: (1) `FieldExtractor` が INSTRUCTION の activities/description・protocol を ENTRY の葉として扱う（少なくとも ACTIVITY.description の ELEMENT）。(2) skip 規則に「葉 0 の非 Observation」も含める（空プロファイルを出さない）。(3) DV_TEXT 葉 → `Condition.code` は `CodeableConcept.text` へ写像するか skip
- 還流先: openehr-rails（(3) は `#35` の写像表）
- ステータス: **(2) は 0.7.1 で解消**（葉 0 の非 Observation entry も skip-and-report、`docs/reports/fsh-log.md` R9）。(1) INSTRUCTION の葉抽出と (3) の写像表は rails #47／#48／#49 待ち

## 18. `OPTParser` が C_ARCHETYPE_ROOT ごとの `term_definitions` を `component_terminologies[archetype_id]` に畳み込み、テンプレート改名（同一アーキタイプ複数ルートの at0000 名）が失われる

- 発見日: 2026-09-25（`skoba/anlage#31` の explore、`docs/design/jp-referral-freeze-batch-plan.md` 0 節 3〜4）
- 対象: openehr-ruby 2.4.3 `lib/openehr/parser/opt_parser.rb:132-163`（各 C_ARCHETYPE_ROOT 直下の `term_definitions` を archetype_id キーの `component_terminologies` へ集約）、`lib/openehr/am/archetype/constraint_model.rb:488-502`（`CArchetypeRoot` は `slot_node_id`／`archetype_id` のみ保持）
- 実測: jp_referral v0.1（organisation ×5・person ×3・clinical_synopsis ×2）で、パース後の at0000 名は organisation 全て「診療科」、person 全て「担当医」、clinical_synopsis 全て「治療経過」——OPT XML 上は「紹介元医療機関」「紹介先医療機関」「医師」「症状経過及び検査結果」等と各ルートで異なる。ルート単位の名前（AD の rename＝様式11 の欄名）は gem の API からは復元できない
- 含意: Anlage のパスカード v1.2（祖先ルート名 `container_labels`）は gem 経路が無いため、`source_xml` の Nokogiri 再解析で per-root の at0000 を読む（案 a、撤去条件付き）。`#19` で撤去した「経路2」と同型の迂回が再び必要になる
- 提案: `CArchetypeRoot` に per-root の `term_definitions`（`{lang => {code => ArchetypeTerm}}`）と（あれば）`term_bindings` を持たせ、`OPTParser` が集約と併せて各ルートにも保持させる。`component_terminologies` の畳み込みは互換のため残す
- 還流先: openehr-ruby
- 起票: **`skoba/openehr-ruby#58`**（2026-09-25、データ損失級として `#31`／`#48` と同格で起票）
- 追記（2026-09-25、jp_referral v0.2、`docs/reports/referral-intake-log.md` R10 4 節）: 影響はルート名だけでなく **ELEMENT の term にも及ぶ**。v0.2 は clinical_synopsis の at0002 をルートごとに「症状経過及び検査結果」「治療経過」へ改名しているが、`component_terminologies` では後勝ちで 1 つに潰れていた。→ 同日裁定で Anlage 側の迂回を ELEMENT term まで拡張（`Opt::TemplateTerms`、R13。カードとフォームのラベルに反映）。撤去条件は同じく #58
- ステータス: **起票済み**（openehr-ruby#58）。Anlage 側の迂回コードの撤去条件として参照する

## 19. `FieldExtractor#entries` が value 属性の代替 RM 型（rm_type_alternatives）を field に載せず、`code_list` 空の DV_CODED_TEXT を主型にする

- 発見日: 2026-09-25（`skoba/anlage#33`、`docs/design/issue33-plan.md` 0 節）
- 対象: openehr-rails 0.7.1 `lib/openehr_rails/opt/field_extractor.rb:179-187`（`value_constraint` が
  C_CODE_REFERENCE を持つ代替を主型に選ぶ、0.5.0 で導入）、`:200-210`（`coded_text_constraints` は
  `code_list: []`／`value_set_uri` を返す）
- 実測: ProblemList／jp_referral の傷病名 at0002（OR 制約 [DV_TEXT, DV_CODED_TEXT]、ICD-11 の
  referenceSetUri）で field は `rm_type DV_CODED_TEXT, code_list [], value_set_uri …` となり、
  DV_TEXT 代替の存在はホストアプリから見えない。Anlage は `Opt::ValueAlternatives` で OPT を
  再走査して補っている（`app/models/template.rb` `build_web_template`）
- 提案: `entries[].fields[].rm_type_alternatives`（value 属性の代替 RM 型、OPT 出現順）を field に
  additive で載せる。主型選択の規約は現状維持でよい（パスカード v1.1 設計判断 9 と同じ）
- 還流先: openehr-rails
- 起票: 統括報告（2026-09-25）によれば rails に **0.8.0 同乗検討で起票済み**。本記録時点で
  `gh issue list --state open` の一覧（#35〜#37・#45〜#49）に該当タイトルは見当たらず、番号は
  未確認——確認でき次第ここに追記する
- ステータス: **Anlage 側で迂回済み**（`Opt::ValueAlternatives`、撤去条件: 上記 field 露出を含む
  openehr-rails へ bump した時点で `ValueAlternatives` を gem 値へ置換）

## 20. `FieldExtractor` の `required` は「entry が必須 かつ 要素が必須」で、0..1 の entry 配下では 1..1 の要素も false になる

- 発見日: 2026-09-25（`skoba/anlage#34`、`docs/reports/referral-intake-log.md` R13）
- 対象: openehr-rails 0.7.1 `lib/openehr_rails/opt/field_extractor.rb:117`（`required: mandatory?(root)`）、`:171`（`required: entry[:required] && mandatory?(element)`）、`:290-293`
- 実測: ProblemList／jp_referral の傷病名 at0002（occurrences 1..1）は entry が 0..1 のため `required: false`。フォームは必須表示も検証もできず、空欄送信が builder のクラッシュに直結した
- 含意: entry の任意性と要素の必須性は別の軸（entry を書くなら要素は必須）。Anlage は `Opt::ElementConstraints` で要素の occurrences 下限を取り、下限 ≥1 を required にしている
- 提案: field に `min_occurrences`（要素自身の下限）を additive で載せ、`required` は要素自身の下限で決める（entry の任意性は entry 側の `required` で表す）
- 還流先: openehr-rails
- ステータス: **Anlage 側で迂回済み**。正式起票は openehr-rails の次回覚醒（#45／0.8.0）で本台帳の項番を添えて中継する（裁定 2026-09-25）

## 21. RM グラフの `datetime_value` 列が DV_DATE_TIME の部分精度を落とし、AQL の読み戻しが UTC iso8601 に正規化される

- 発見日: 2026-09-25（`skoba/anlage#35`、R13）
- 対象: openehr-rails 0.7.1 `lib/openehr_rails/rm/graph_builder.rb:161-162`（`datetime_value: parse_time(hash['value'])`、`:187-191` `Time.zone.parse`）、`lib/openehr_rails/rm/rm_object_builder.rb:177-178`（`dv_date_time(dv.datetime_value)` → `Time#iso8601`）
- 実測: canonical JSON で `"2026-03-01"`（日付精度）として commit した DV_DATE_TIME を AQL で SELECT すると `"2026-03-01T00:00:00Z"`。`"2026-03-15T00:00:00"`（TZ 無し）も `Z` 付きになる。DV_DATE／DV_TIME は文字列列（`date_value`／`time_value`）なので精度を保つ
- 含意: 「存在しない精度（午前 0 時）を付けない」は正本（Anlage の `compositions.rm_composition`）でしか成立せず、AQL の権威ストアでは午前 0 時 UTC が捏造される。紹介状の発症日（日付精度）を AQL で扱う場面（`spec/demo/` Q4 の期間 WHERE）に影響
- 提案: `datetime_value` と並べて元の ISO 文字列（`datetime_text`）を保持し、`RmObjectBuilder` はそれを優先して DvDateTime を組む（openehr-ruby#59 の解消と併せて部分精度を往復させる）
- 還流先: openehr-rails（＋openehr-ruby#59）
- ステータス: **観察ログ**。正式起票は openehr-rails の次回覚醒（#45／0.8.0）で本台帳の項番を添えて中継する（裁定 2026-09-25）。openehr-ruby 側（#58・#59）は第 2 巡マガジンで扱う（既定）
- 追記（2026-11-29、skoba/anlage#320）: openehr-rails 0.16.0（openehr-rails#92、openehr ~> 2.10）で解消した。AQL は DV_DATE・DV_DATE_TIME を書かれたまま受け取り、`SELECT` も書かれたまま返す（帳票で日付だけを書いた発症日時は `2026-03-01`）。実測は `spec/system/demo_problem_list_spec.rb` と `docs/design/record-time-zone-plan.md` 3.3 節

## 22. `FieldExtractor` が埋め込みルートの path を `items[at0000]` で書き、field 名を宿主アーキタイプで名前空間化し、DV_QUANTITY の units を先頭 1 つしか載せない

- 発見日: 2026-09-25（`skoba/anlage#37`／`#38`、`docs/reports/referral-intake-log.md` R14）
- 対象: openehr-rails 0.7.1 `lib/openehr_rails/opt/field_extractor.rb:137-138`（`node_path += "[#{child.node_id}]"`——埋め込み C_ARCHETYPE_ROOT でも node_id＝at0000。anlage `#29` と同型）、`:155-171`（`field_name(entry[:concept], …)` が宿主の concept で命名、`archetype_id` は正しい）、`:189-198`（`quantity_constraints` は `constraint.list&.first` の units のみ）
- 実測: LabResultReport の分析結果 at0001 は path `…/data[at0003]/items[at0000]/items[at0001]/value`、name `laboratory_test_result_at0001`。bmi の body_mass_index は OPT に units 2 件（`kg/m2`／`[lb_av]/[in_i]2`）があるが field は先頭のみ
- Anlage 側: `Template.build_web_template` が `Opt::ElementConstraints` の対応表で path を archetype_id 述語に訂正し name を自アーキタイプで名前空間化、`units_list` を付与（撤去条件: gem が同等を載せた版へ bump）
- 提案: 埋め込みルートは `[archetype_id]` 述語で書く（パスカード・AQL と一致）、name は自アーキタイプの concept、`units_list`（全 list item の units）を additive で載せる
- 還流先: openehr-rails
- ステータス: **Anlage 側で迂回済み**。正式起票は openehr-rails の次回覚醒（#45／0.8.0）で本台帳の項番を添えて中継する（裁定 2026-09-25）

## 23. FHIR `profile_id` が archetype_id だけから id を作り、同じアーキタイプを使う 2 テンプレートの StructureDefinition が衝突する

- 発見日: 2026-10-12（`skoba/anlage#47` explore、`docs/reports/demo-integration-log.md` R1 5 節）
- 対象: openehr-rails 0.7.1 `lib/openehr_rails/fhir/profile_generator.rb:203-204`（`"openehr-#{archetype_id.delete_prefix('openEHR-EHR-').parameterize.dasherize}"`）、`fsh_generator.rb:203`（同じ）
- 実測: `ProfileGenerator.new(opt).profiles.map { _1[:id] }` → ProblemList `["openehr-evaluation-problem-diagnosis-v1"]`、jp_referral `["openehr-evaluation-problem-diagnosis-v1", "openehr-observation-story-v1"]`。両テンプレートの problem_diagnosis は制約が違う（jp_referral は at0002 の ICD-11 束縛・at0077 を持つ）のに同 id
- Anlage 側: facade は先勝ち（`fhir/profiles_controller.rb:24-29`）。凍結前は暫定しない（`docs/backlog.md` 15）
- 提案: id／url／name をテンプレートで修飾する（またはオプション）。JSON と FSH は 1 つの表から導出する
- 還流先: openehr-rails
- ステータス: **起票済み** [skoba/openehr-rails#55](https://github.com/skoba/openehr-rails/issues/55)（2026-10-12、裁定により次回覚醒を待たず起票）

## 24. AQL の path 評価が ArchetypePredicate の name 値（`[openEHR-EHR-CLUSTER.x.v1, '名前']`）を捨て、同アーキタイプの兄弟に fan-out する

- 発見日: 2026-10-20（openehr-rails 0.8.0 への lock bump、`docs/reports/demo-integration-log.md` R4）
- 対象: openehr 2.4.3 `lib/openehr/aql/engine/path_evaluator.rb:115-119`（`predicate_path_text` が `Model::ArchetypePredicate` に対し `predicate.archetype_id` だけを返す。`NodePredicate` は `node_predicate_path_text` で `"#{code}, '#{value}'"` を付ける）。パーサは値を保持している（`parser.rb:184` `ArchetypePredicate.new(archetype_id:, value:)`）。openehr-ruby master `a02fa1d` も同じ
- 実測: `spec/integration/jp_referral_aql_spec.rb` の構造骨格（実 at-code、protocol 配下に organisation CLUSTER 2 件＝紹介元／紹介先）に `i/protocol[at0008]/items[openEHR-EHR-CLUSTER.organisation.v1, '紹介先医療機関']/items[at0001]/value/value` → `ExecutionError: path segment "items[...]" matched 2 items (fan-out SELECT paths are not yet supported)`（`path_evaluator.rb:96`）
- 含意: PATHABLE 側は name で絞れる（`rm/common/archetyped.rb:98-111` `select_by_predicate` が `segment.name` を比較）ので、評価器が値を path 文字列へ渡すだけで足りる見込み。同アーキタイプを name で区別するテンプレート（jp_referral の紹介元／紹介先）は、現行では AQL で引けない
- 提案: `predicate_path_text` の ArchetypePredicate 分岐を NodePredicate と同形にする（String 値なら `"#{archetype_id}, '#{value}'"`、Parameter は未対応エラー）。WHERE 側（`contains_resolver.rb:150`）の扱いも併せて確認
- 還流先: openehr-ruby
- ステータス: **起票済み** [skoba/openehr-ruby#60](https://github.com/skoba/openehr-ruby/issues/60)（2026-10-20、裁定により即起票。openehr-ruby `docs/backlog.md` Round 2 magazine 首位群 `96eb4e2`）

## 25. AQL の SELECT で COMPOSITION の `archetype_details/template_id/value` に到達できない

- 発見日: 2026-10-20（`skoba/anlage#47` 変更 5、`docs/reports/demo-integration-log.md` R10）
- 対象: openehr 2.4.3 `lib/openehr/aql/engine/path_evaluator.rb`（`archetype_details` は `path_attributes` 宣言にも `ALLOWED_TERMINAL_HOPS`〔magnitude/name/value〕にも無い）
- 実測: `SELECT c/archetype_details/template_id/value …` → `OpenehrRails::Aql::UnsupportedFeature: unsupported path attribute "archetype_details" on a OpenEHR::RM::Composition::Composition`
- 含意: 横断クエリで出所テンプレートを並記できない。anlage は Composition 名（`c/name/value`）で代替（デモクエリ 5）。10 項（defining_code）・#48（events/time）と同じ「終端ホップの許可リスト」の類。openEHR の AQL 仕様では `archetype_details/template_id/value` は一般的な射影
- 還流先: openehr-ruby（#49 の設計議論〔ホップ拡張方針〕に事例として足すのが自然）
- 関連: [anlage#54](https://github.com/skoba/anlage/issues/54)（同根: フォーム経路の Composition はルートに archetype_details を持たず、RM 側の template_id も nil。本項が解消しても、#54 が残る限りフォーム経路の記録の template_id は引けない）。裁定 2026-10-21 で #54 は凍結後・12 月の最初の修正候補
- ステータス: 観察


## 26. `TerminologyID.new(name:)` で組んだ値が、`RMJSONSerializer` で `value` を持たずに直列化される

- 発見日: 2026-11-24（`docs/design/rm-attributes-without-inputs.md` 4 節の 1、`docs/reports/m2-log.md` R3）
- 対象: openehr 2.4.3 `lib/openehr/rm/support/identification.rb:152-170`（`TerminologyID#initialize` は `value:` が無いとき `name`・`version_id` だけを設定し、`value` はメソッドで合成する）、`lib/openehr/serializer/rm_json_serializer.rb:29-30`（`@name` を直列化の対象から外している）
- 実測: `CodePhrase.new(terminology_id: TerminologyID.new(name: "ISO_639-1"), code_string: "ja")` を直列化すると `{"_type":"CODE_PHRASE","code_string":"ja","terminology_id":{"_type":"TERMINOLOGY_ID"}}`。`TerminologyID.new(value: "ISO_639-1")` なら `"value":"ISO_639-1"` が出る
- 含意: `name:` は公開されているコンストラクタの引数なのに、それで組むと canonical JSON から用語体系の ID が落ちる。13 項（ArchetypeID の `value`）と同じ類。anlage は `value:` で組むように直す（設計書 5 節の 1）
- 提案: 直列化のとき `value` を必ず出す（`@value` が無ければ `value` メソッドの結果を使う）
- 還流先: openehr-ruby
- ステータス: 観察（再現は上の 1 行。Issue の起票と文面は人間）

## 27. `TerminologyService.has_code_for_group?` の既定の実装が常に true を返し、COMPOSITION の category の検査が効かない

- 発見日: 2026-11-24（同上、4 節の 2）
- 対象: openehr 2.4.3 `lib/openehr/terminology_service.rb:21-23`（既定の provider の `has_code_for_group?(_group_id, _code)` が `true`）、`lib/openehr/rm/composition.rb:41`（`category code is invalid` の検査がこれを使う）
- 実測: `OpenEHR::TerminologyService.has_code_for_group?('composition category', 'zzz')` が true。anlage は category の値とコードを逆に入れていた（`value` が `"433"`、`code_string` が `"event"`）が、gem の検査を通っていた
- 含意: 検査があるように見えて、既定では何も確かめていない。openEHR の用語（composition category は 431 persistent・433 event など）を provider が持てば、この種の取り違えは構築の時点で落ちる
- 還流先: openehr-ruby
- ステータス: 観察

## 18 項の追記（2026-11-24）: anlage の迂回を撤去した

- openehr 2.5.0（[skoba/openehr-ruby#58](https://github.com/skoba/openehr-ruby/issues/58)）で `CArchetypeRoot#term_definitions` がルートごとの値を持つようになった
- anlage の迂回 `Opt::TemplateTerms`（OPT の XML の再解析）を撤去し、`Opt::RootTerms`（パース済みの OPT を辿る）に置き換えた（`skoba/anlage#104`）
- 実測: 6 つの fixture の OPT すべてで、迂回の出力と gem からの出力が一致した。違いは 1 点だけで、gem はテンプレートのルート（COMPOSITION の definition）の用語も持つ（迂回は持たなかった。キーは `""`）
## 19・20・22 項の追記（2026-11-24）: openehr-rails 0.9.0 で解消し、anlage の迂回を撤去した

- 0.9.0 の `FieldExtractor` は、埋め込みルートの path（`[archetype_id]`）、自アーキタイプで名前空間化した field 名、
  `root_path`、`rm_type_alternatives`、`min_occurrences`、`units_list` を出す
- 実測: 6 つの fixture の OPT すべてで、anlage の訂正後の値と一致した（`spec/models/template_spec.rb` の「#111 web_template の field は
  0.9.0 の FieldExtractor の値をそのまま使う」で pin）
- anlage の迂回 `Opt::ElementConstraints`・`Opt::ValueAlternatives`・`Template.rewrite_embedded_field` の訂正を撤去した（`skoba/anlage#111`）
- 20 項の `required` は、gem が意味を変えずに `min_occurrences` を足す形で解決した。anlage は「要素の下限 ≥1 も required」の規則を残す
- 残る違い: 同じアーキタイプの複数 ENTRY の field の `label` は、gem では後勝ち（jp_referral の 1 つめの clinical_synopsis が「治療経過」になる）。
  anlage はルート別の名前（openehr 2.5.0 の per-root term_definitions）で上書きしている

## 23 項の追記（2026-11-24）: openehr-rails 0.9.0 でも残る

- 実測（0.9.0）: ProblemList と jp_referral の `fhir_profile_ids` は、どちらも `openehr-evaluation-problem-diagnosis-v1` を含む

## 28. 論理削除した composition が、AQL の既定の scope と engine の EHR の画面から外れない（openehr-rails 0.9.0）

- 観察（2026-11-25、`skoba/anlage#140`）: gem の REST の DELETE（`app/controllers/openehr_rails/openehr_api/compositions_controller.rb:57-65`）は、
  head を同じ uid で commit し直して、その版の `lifecycle_state_code` を 523 にする。新しい行は `latest_version: true` のまま
- `Aql::Executor` の既定の `composition_scope` は `Composition.latest`（`lib/openehr_rails/aql/executor.rb:10-11`）で、lifecycle を見ない。
  そのため削除した記録が AQL の結果に残る。engine の EHR のタイムライン（`ehrs/show`）も同じく除かない
- 加えて、削除の commit の Contribution の change_type は `amendment` のまま（`composition_committer.rb:195` 付近。`deleted` が使われない）
- anlage の扱い: 画面（カルテ記録一覧・患者の画面）からは、anlage の側で削除済みを外す（`Composition.deleted_uids`）。AQL からは外れない（既知の制限）
- 根拠を揃えるもの: 削除の版を除く scope を既定にするか、`Executor.execute(aql, composition_scope:)` の推奨の scope を gem が持つか。
  再現の spec は anlage の `spec/requests/record_delete_spec.rb`（削除の版の lifecycle 523 を確認）に AQL の 1 例を足せば作れる

## 16・23・25 項の追記（2026-11-25）: openehr 2.6.0・openehr-rails 0.10.0 で見たこと（`skoba/anlage#146`）

- **16 項（context）**: 解消を確かめた。
  - `CompositionCommitter.commit(…, context_start_time:)` の値は `context_start_time` 列に入る。
  - `RmObjectBuilder#build_event_context`（0.10.0 `lib/openehr_rails/rm/rm_object_builder.rb:97-106`）が EVENT_CONTEXT を組む。
  - `WHERE c/context/start_time/value` は期間で絞れる。
  - anlage は保存した時刻を渡す（`app/lib/opt/rm_composition_committer.rb`、spec は `spec/requests/referral_date_query_spec.rb`）。
  - `setting` は gem が固定の `other`（コード `other`）で組む。openEHR 用語の setting にこのコードは無い（推論。用語集は読んでいない）。
    anlage では決めない。OPT に制約が無いため。
- **23 項（FHIR の profile id）**: 0.10.0 で解消。id はテンプレートで修飾される（例 `openehr-problemlist-evaluation-problem-diagnosis-v1`）。
  - anlage の pin を追随した。
  - `/fhir/r5/StructureDefinition/<id>` の URL も変わる。
- **25 項（`archetype_details/template_id`）**: 層が移った。
  - openehr 2.6.0 では `SELECT c/archetype_details/template_id/value` が例外にならない。
  - ただし値は全行 nil（実測: `rake demo:reset` の 6 件。jp_referral の骨格は canonical に `archetype_details.template_id` を持つ）。
  - `template_id` 列には値が入っている（実測: 6 件とも `ProblemList` などの template_id）。
  - 原因（ソースを読んだ）: openehr-rails 0.10.0 `lib/openehr_rails/rm/rm_object_builder.rb:74-95` の `build_composition` が
    `archetype_details` を渡していない。AQL の dataset は `Rm::Composition#to_rm` を使う（`aql/dataset_adapter.rb:9`・`:51`）。
  - 還流先: openehr-rails（`build_composition` が `template_id` 列と `rm_version` 列から ARCHETYPED を組む）。
  - anlage の扱い: 出所の表示は `c/name/value` のまま。切り替えは openehr-rails の修正の版のあと（R-20261124-20 作業列 3 の残り）。
  - 再現: anlage の `spec/lib/evaluation/aql_scorer_spec.rb` の例を `c/archetype_details/template_id/value` にして、
    demo_initial の行が nil で返ることを見る。
  - 起票の文面の案は `docs/reports/openehr-bump-log.md` R1。

## 29. AQL の `CONTAINS (A OR B)` が、片方しか当たらない行で `unbound variable` になる（openehr 2.6.0）

- 現象（実測、2026-11-26。openehr 2.6.0・openehr-rails 0.10.0。はじめに見たのは 2.5.0・0.9.0、2026-11-25）:
  - `SELECT o/…/magnitude, o2/…/magnitude FROM EHR e CONTAINS COMPOSITION c CONTAINS (OBSERVATION o[openEHR-EHR-OBSERVATION.blood_pressure.v1] OR OBSERVATION o2[openEHR-EHR-OBSERVATION.blood_pressure.v2])`
    → `OpenEHR::AQL::SemanticError: unbound variable: "o"`
  - SELECT に `o` だけを書いても同じ（`o` が束縛されない行、つまり v2 だけを含む composition で落ちる）
  - 落ちる場所: `openehr-2.6.0/lib/openehr/aql/engine/binding.rb:9`（`Binding#[]` の `Hash#fetch`）
- 期待（推論。AQL の仕様は読んでいない）: OR の片方だけが当たった行では、当たらなかった側の変数のパスは null になる
- 使いどころ: アーキタイプの版をまたいで引く（blood_pressure の v1 と v2 を 1 本の AQL で）。`docs/design/s2-cross-version-plan.md` 2 節
- anlage の扱い: 版ごとに別の AQL を組み、行をアプリの側でつなぐ（`QueryBuilder::CrossVersion`、`skoba/anlage#154`）。
  上流が直っても、この作りは変えない（R-20261125-11）。迂回ではなく設計なので、消す条件は無い
- 再現: demo_initial（`rake demo:reset`）に、patient_blood_pressure.v1 の記録を 1 件足して、上の AQL を `OpenehrRails::Aql::Executor.execute` に渡す
  （記録の足し方は `spec/lib/query_builder/cross_version_spec.rb` の `before`）
- 還流先: openehr-ruby（AQL エンジン）。上流への連絡は統括が行う（R-20261125-12）。anlage のセッションは投稿しない

## 30. AQL のパスで `archetype_node_id` に届かない（openehr 2.6.0）

- 現象（実測、2026-11-26。openehr 2.6.0・openehr-rails 0.10.0。はじめに見たのは 2.5.0・0.9.0、2026-11-25）:
  - `SELECT o/archetype_node_id FROM EHR e CONTAINS COMPOSITION c CONTAINS OBSERVATION o[openEHR-EHR-OBSERVATION.blood_pressure.v2]`
    → `OpenehrRails::Aql::UnsupportedFeature: unsupported path attribute "archetype_node_id" on a OpenEHR::RM::Composition::Content::Entry::Observation`
  - WHERE でも同じ（`CONTAINS OBSERVATION o WHERE o/archetype_node_id MATCHES {"…v1", "…v2"}`）
- 原因（ソースを読んだ）: 終端のホップの許可リスト `ALLOWED_TERMINAL_HOPS`（`lib/openehr/aql/engine/path_evaluator.rb`）に `archetype_node_id` が無い
- 使いどころ: 述語なしで ENTRY を束ね、行がどのアーキタイプ（版）から来たかを列に出す。29 項の別の解き方にもなる
- anlage の扱い: 版ごとに別の AQL を組むので、行の出どころはアプリの側で分かる。上流を待たない
- 還流先: openehr-ruby（AQL エンジン）。25 項（`archetype_details`）と同じ類。上流への連絡は統括が行う（R-20261125-12）

## 25・28 項の追記（2026-11-26）: openehr 2.6.1・openehr-rails 0.11.0 で解消（`skoba/anlage#177`）

- **25 項（`archetype_details/template_id`）**: 解消。0.11.0 の `Composition#to_rm` が、行の `template_id` から `archetype_details` を組み直す（openehr-rails #64）。
  - 実測: `rake demo:reset` の 65 件で、`SELECT c/archetype_details/template_id/value` が `ProblemList` などを返す。`c/uid/value` も返す。
  - anlage は、デモクエリ 5 の出所を template_id に切り替えた。
- **28 項（論理削除が AQL から外れない）**: 解消。0.11.0 の `Executor.execute` の既定の scope が `latest.not_deleted`（openehr-rails #81）。
  - anlage の削除は、gem の `CompositionCommitter.delete` を使うようにした。Contribution の変更の種類も `deleted` になる。
  - spec は `spec/requests/record_delete_spec.rb`。
- 残る観察: 0.11.0 でも、COMPOSITION の `composer`・`language`・`territory`・`feeder_audit`、EVENT_CONTEXT の `health_care_facility` に AQL は届かない（実測: `unsupported path attribute`）。いまの anlage の画面と評価は使っていない。

## 31. FHIR facade の Observation と StructureDefinition が、実行時に登録したテンプレートを見ない（openehr-rails 0.11.0）

- 観察（2026-11-27、`skoba/anlage#193`、`docs/design/m3-plan.md` 9.3 の実測）: anlage（RM グラフへ `CompositionCommitter` で入れる経路）では、
  `GET /openehr/fhir/Observation` が常に `total: 0`、`/Observation/:id` は 200 になる id が無い。
  `GET /openehr/fhir/StructureDefinition/:id` は、anlage の Template から作れる id でも 404
- 根拠: `app/controllers/openehr_rails/fhir_controller.rb` の `search`・`resolve` は `Fhir::ResourceRegistry`（`Storable` を include した model）を引く。
  `lib/openehr_rails/fhir/profile_repository.rb` の `from_registry` は `::OpenehrTemplate` を引く。RM グラフ（`Rm::Composition`）と、
  ホストのアプリが持つテンプレートの表は見ない
- 汎用の価値: 「OPT を置けば FHIR facade が動く」を、scaffold の無い実行時の経路でも成り立たせるには、facade が RM グラフを
  引く口（または、ホストのアプリがテンプレートと記録を渡す口）が要る。再現手順は上の 3 つの GET（Basic 認証つき、`demo:reset` のあと）
- 状態: 観察。起票は根拠が揃ってから（起票と上流への投稿は人間）

## 31 項の追記（2026-11-27）: 届かない段の表と、広げる形（案 B。R-20261127-10 の 2）

- 出どころ: `docs/design/fhir-read-plan.md` 2 節・4 節（openehr-rails 0.11.0・0.12.0 の読み取り）。起票は要らない
  （統括が openehr-rails のセッションに伝えた。R-20261127-11）

| 段 | gem のコード | 前提にしているもの |
|---|---|---|
| どのリソースがあるか | `lib/openehr_rails/fhir/resource_registry.rb` の `discover_from_templates`・`entries_for` | gem の `OpenehrTemplate.operational` と、scaffold した model の `FIELD_MAP` |
| 記録を集める | `app/controllers/openehr_rails/fhir_controller.rb` の `scoped_records` | scaffold した model の表（1 記録 = 1 行） |
| 記録をリソースにする | `lib/openehr_rails/fhir/serializer.rb` の `Serializer.new(record).observations` | `record.public_send(field[:name])`、`id`・`ehr_id`・`composed_at` |
| 1 件を引く | `fhir_controller.rb` の `resolve`（id は「<model の id>-<slug>」） | model の主キー |
| プロファイル | `lib/openehr_rails/fhir/profile_repository.rb` の `from_registry` | `::OpenehrTemplate` |

- 広げる形（案 B）: `Serializer` を、Storable の record ではなく「field の一覧と値と、患者・時刻」を受ける形に分け、
  `ResourceRegistry` に、ホストのアプリがテンプレートと記録を渡す口（source）を足す。
  対応（`Fhir::TypeMap`、`ProfileGenerator`）は今のまま共有する。scaffold の経路と実行時の経路が、同じ入口（検索・1 件・CapabilityStatement）を使う
- anlage の側の続き: 先方の版が公開されたら、source を 1 つ登録する PR（依存を変えるので、マージは人間）と、
  Postman のコレクションに Observation の検索を戻す（R-20261127-10 の 2）。それまで既知の制限 19 のまま
- 2026-11-28 追記: 先方の 0.14.0 で source の口（`OpenehrRails::Fhir.template_source`）が入り、0.14.1 で日時の形が直った。
  anlage は 0.14.1 に上げて source を 1 つ登録し（`config/initializers/openehr.rb`、`skoba/anlage#273`）、Postman に Observation と Condition を戻した。既知の制限 19 は解消

## 32. AQL の `ORDER BY … DESC` で、値の無い行が最初に来る（openehr 2.9.0）

- 観察（2026-11-28、`skoba/anlage#242` の続き、PR #267 の実測。R-20261128-3）: クエリビルダーの、日時の項目での並べ替えを
  `demo_initial` で実行すると、昇順では発症日時の無い 5 件が最後に来るが、降順では最初に来る
- 起票先: [skoba/openehr-ruby#151](https://github.com/skoba/openehr-ruby/issues/151)（R-20261128-8。根拠と再現の表は Issue にある。
  `lib/openehr/aql/engine.rb` の `compare_bindings` が、値の無い行との比較も含めて、降順で結果を反転していた）
- 状態（2026-11-28 に読んだ）: 修正は openehr-ruby の PR #152 で master `013fa6d` に入った。Issue は閉じている。
  RubyGems の最新は 2.9.0 で、修正を含む版は、まだ公開されていない
- anlage の側: 回避策は入れていない（エンジンのままにした）。クエリビルダーの画面と文書に、降順のときの値の無い行の位置を
  説明する文は無い（`app/`・`docs/nl-query.md`・`docs/demo/ui-vocabulary.md` を引いて確かめた）ので、直すものは無い。
  測定の採点（`app/lib/evaluation/grounding/scorer.rb` の並びの検査）は、値の無い行を見ないので、この件に左右されない
- 続き: 修正を含む openehr の版が公開されたら、版上げ（依存の更新。マージは人間）のあとで、降順でも値の無い行が最後に来ることを確かめる

## 32 項の追記（2026-11-29）: openehr 2.10.0 で解消（R-20261128-17、R-20261129-8）

- 実測（anlage main `fb86576`。lock は openehr 2.10.0、openehr-rails 0.15.0。`demo_initial`）: クエリビルダーで、ProblemList の
  プロブレム・診断名と発症日時を、発症日時で並べ替えた（`QueryBuilder::Runner`）。18 行のうち、発症日時の無い 5 行は、
  昇順でも降順でも、最後（14〜18 行目）に来る。降順の先頭は `2026-06-08T00:00:00Z`、昇順の先頭は `2015-03-01T00:00:00Z`
- 日時の比べ方（2.10.0 から、`…/value` の比較が、文字でなく日時になった）: 測定に使う問いの正解の行は、変わらなかった
  （`spec/lib/evaluation/nl_queries_spec.rb` と `spec/lib/evaluation/grounding` の 49 例が、`fb86576` で green。期待値は変えていない）
- anlage の側: 直したものは無い（回避策を入れていなかった）
- 残り: 部分的な日付（年まで、月まで）の記録に対して、期間の条件がどう当たるかは、測っていない。`demo_initial` には、
  部分的な日付の記録が無い（索引の日時の項目 4 つを引いた。値があるのは ProblemList の発症日時の 13 件で、どれも
  `2015-03-01T00:00:00Z` の形の 20 文字。ほかの 3 つの項目は、値が 1 件も無い）

## 33. AQL の日時の比較と並べ替えで、部分的な値と、時差の無い値の扱い（openehr 2.12.0。観察）

裁定 ID: R-20261130-2。実測と表は `docs/reports/aql-partial-date-range.md`（anlage main `c0ab8e6`、openehr 2.12.0、openehr-rails 0.16.0）。
不具合の報告ではなく、決まりから出ることの観察。gem の注釈（`lib/openehr/aql/engine/temporal_comparison.rb`）のとおりに動いている。

- 比較は、両方にある部品だけを比べ、共通の細かさまで同じなら「同じ」。なので、期間の条件（`>= from AND < to`）に対して、
  月まで・年までの記録は、下限では拾われ（「同じ」は `>=` に当たる）、上限では落ちる（「同じ」は `<` に当たらない）。
  「入るかもしれないものを含める」とも「確かに入るものだけ」とも、言い切れない（報告の 3.1）
- 時差の無い値を、比較は「書かれたまま」、並べ替えは「UTC として」読む。日付だけの `2025-10-01` は、比較では
  `2025-10-01T08:59:59+09:00` と同じだが、並べ替えでは、それより後に来る（報告の 4）
- 仕様（QUERY 3.12.5）は、どちらも決めていない（gem の注釈の記述）。上流に出すなら、まず、決まりを文書（README か仕様への問い）に
  書くかどうかの相談。anlage の側には、いまのデモと評価の結果に出る違いは無い（`demo_initial` の発症日時は、どれも日付だけ）
- 起票は、していない（挙動は決まりのとおりで、再現の手順は報告にある。出すかどうかは、統括・人間の判断）

## 34. other_context の空の `items` が、REST の読み出しで落ちる（openehr-rails 0.17.0）

- 観察（2026-11-30、`skoba/anlage#342`）: `/openehr/v1` に、context の other_context を `{"_type":"ITEM_TREE","archetype_node_id":"at0006","name":{…"Tree"},"items":[]}`
  （ProblemList.opt の other_context）で commit すると、201 で受ける。GET で返る other_context には `items` が無い（空の配列が落ちる）。
  中身のある `items`（CLUSTER.address.v1 の at0002）は、書いたまま返る（`spec/requests/openehr_other_context_spec.rb`）
- openehr-rails の CHANGELOG 0.17.0 は「REST (canonical JSON) returns it as committed」。空の配列が落ちるのが、決めた形か見落としかは、まだ確かめていない
  （openehr-rails の canonical JSON の組み立てを読んでいない）。昇格の前に、content の側の空の `items` がどう返るかと並べて確かめる
- anlage の側: 回避策は入れていない（帳票は other_context を書かない）

## 35. DV_TEXT が先に並ぶ項目で、内部コードの選択肢が field に出ない（openehr-rails 0.17.0）

- 観察（2026-12-25、`skoba/anlage#365`）: 値の制約が DV_TEXT、DV_CODED_TEXT（内部コードの code_list つき）の順に並ぶ ELEMENT は、field の `rm_type` が DV_TEXT になり、
  `code_list` が付かない。`lib/openehr_rails/opt/field_extractor.rb` の `value_constraint` が、外の値集合を参照する代替が無ければ `children.first` を採るため
- 影響: anlage の帳票では自由記載（`coded_free`）になる。`openEHR-EHR-CLUSTER.problem_diagnosis_outcome.v0`（openehr-templates-jp `e2d226c`）の転帰 at0001 が、この並び
- 測り方: ProblemList.opt に、その CLUSTER を差し込んだ手元の OPT で確かめた（コミットしていない）。実物の OPT では、まだ確かめていない
- anlage の側: 回避策は入れていない。テンプレートで DV_CODED_TEXT だけに絞れば選択肢になる
