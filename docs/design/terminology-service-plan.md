# 簡易の用語サービス（病名登録のための）

裁定 ID: R-20261129-9 の 3（計画）、R-20261129-10（ゲート報告 `docs/reports/terminology-service-gate.md` への回答）。
状態: 1〜3 段を実装中（`skoba/anlage#322`〜`#324`）。4 段は 9 節（`skoba/anlage#369`、2026-12-25）。

回答で決まったこと（R-20261129-10）: G1 は案 a（病名登録の OPT を人間が作る）。コード体系の URI は JP Core 1.2.0（4.6 節の表）。
**記録に残すコードの軸は病名管理番号**（傷病名コードではない）。傷病名コード・病名交換用コード・ICD-10 は lookup の属性。
G3 は案 a。G4 は、修飾語のコードを OPT の修飾語の欄に入れる（OPT が届くまで、修飾語の保存は実装しない）。G5 は案 a。G6 は進める。G7 はセッションが抜き出す。

- 基準点: anlage main `fb86576`（openehr 2.10.0、openehr-rails 0.15.0）
- 関連: 外部値集合の入力（`docs/backlog.md` 13 項、`docs/design/issue33-plan.md` 1 節 A）、
  パスカードの `bindings.display: null`（`docs/design/pathcards-schema-v1.md` 1 節）、絶対規律 3・6・7（`CLAUDE.md`）

## 1. ねらい

日本の電子カルテでは、病名を登録する。病名は、標準の病名を検索して選ぶ（自由記載ではなく、コードの付いた病名にする）。
そのために、Anlage の中に小さな用語サービスを置く。帳票・パスカード・FHIR の読み出しは、病名のコードと名称を、このサービスの口だけから引く。

## 2. いまの状態（実測）

- 外部値集合だけを持つ DV_CODED_TEXT は、登録のときに `input_kind` を 1 度だけ決める（`app/lib/opt/input_kind.rb:23-32`。
  `app/models/template.rb:201`）。DV_TEXT の代わりがあれば `coded_free`（自由記載を DV_TEXT で保存）、無ければ `coded_manual`
  （system と code を手で入れる。`app/lib/opt/composition_builder.rb:358-361`）
- 手元の本物の OPT で、外部値集合を持つ欄は 2 つ。どちらも ICD-11 MMS に結び付いていて、`coded_free` になる
  （2026-11-29、`RAILS_ENV=test bundle exec rails runner` で `Template.build_from_opt_xml` を実行）:

  | OPT | 欄 | `rm_type_alternatives` | `value_set_uri` | `input_kind` |
  |---|---|---|---|---|
  | `spec/fixtures/opt/ProblemList.opt` | `problem_diagnosis_at0002` | DV_TEXT, DV_CODED_TEXT | `terminology:http://id.who.int/icd/release/11/mms` | coded_free |
  | `spec/fixtures/opt/jp_referral.opt` | `problem_diagnosis_at0002` | DV_TEXT, DV_CODED_TEXT | `terminology:http://id.who.int/icd/release/11/mms` | coded_free |

- つまり、**いまの OPT は、傷病名マスターを値集合として指していない**。傷病名マスターを入れても、OPT の値集合の URI だけでは、
  どの欄に結び付けるかが決まらない（ゲート報告の G1）
- 用語のための表、ローダー、HTTP の口は無い。FHIR の口は、gem のエンジン（`config/routes.rb:2` の `mount OpenehrRails::Engine => "/openehr"`）と、
  Anlage の `get "fhir/r5/StructureDefinition/:id"`（`config/routes.rb:57`）だけ

## 3. 形

### 3.1 モジュールと口

`Terminology`（`app/lib/terminology/`）。口は 1 つで、3 つの操作を持つ:

| 操作 | 入力 | 出力 |
|---|---|---|
| `lookup(system:, code:)` | コード体系とコード | 名称（基本名称）、カナ、状態（使える・廃止）、移行先、分類コード（体系とコードの組の並び） |
| `expand(value_set:, filter:, count:)` | 値集合、検索の文字、件数 | 候補（コード、名称）の並び。廃止の病名は既定で出さない |
| `validate_code(value_set:, system:, code:, display: nil)` | 値集合とコード（名称があれば名称も） | 正しいか、正しくないときの理由、正しい名称 |

- 帳票・パスカード・FHIR の読み出しは、この 3 つだけを呼ぶ。表を直接読まない
- マスターを入れていないときは、`expand` は空、`lookup` と `validate_code` は「この体系は入っていない」を返す。呼ぶ側は、いまの動きのまま（5 節）

### 3.2 HTTP（FHIR の用語サービスの形）

同じ 3 つを、FHIR R5 の操作の形で出す。置き場所は、Anlage の FHIR の口（`/fhir/r5/...`）にそろえる:

- `GET /fhir/r5/CodeSystem/$lookup?system=…&code=…` → `Parameters`
- `GET /fhir/r5/ValueSet/$expand?url=…&filter=…&count=…` → `ValueSet`（`expansion.contains`）
- `GET /fhir/r5/ValueSet/$validate-code?url=…&system=…&code=…&display=…` → `Parameters`（`result`、`message`、`display`）

読むだけ。認証は、いまの Basic 認証のまま（`docs/design/basic-auth-plan.md`）。公開する URL を足すので、ゲートの対象（「必ず止まる」2）。

## 4. 中身

### 4.1 入れるもの

最初は、レセプト電算処理システムの **傷病名マスター** と **修飾語マスター**（診療報酬情報提供サービスが配る）だけ。
運用者が、マスターのファイルを自分で取り、rake で入れる（`terminology:load`）。**マスター全体は、リポジトリに置かない**（絶対規律 6）。

### 4.2 並び（公開されている仕様説明書から）

出どころ: 「レセプト電算処理システム マスターファイル仕様説明書」（令和 8 年 11 月 12 日の版。
`https://shinryohoshu.mhlw.go.jp/shinryohoshu/file/spec/R08rec1.pdf`）の「（１）傷病名マスター（旧傷病名管理ファイル）」
「（２）修飾語マスター」と、ファイルレイアウト（`https://shinryohoshu.mhlw.go.jp/shinryohoshu/file/spec/R08rec3.pdf`）。2026-11-29 に読んだ。

- 区切りはカンマ。数字の項目は、前のゼロを省く（ファイルレイアウトの表の注）
- 傷病名マスターは 46 項目。ローダーが使う項目:

  | 項番 | 項目 | 使いかた |
  |---|---|---|
  | 1 | 変更区分（0 同じ、1 抹消、2 復活、3 新規、5 変更、9 廃止） | 取り込みの判定。9 は旧傷病名管理ファイルへ移ったことを表す |
  | 2 | マスター種別（`B` 固定） | ファイルの見分け |
  | 3 | 傷病名コード（数字 7 桁） | コード |
  | 4 | 移行先コード（数字 7 桁） | 廃止のときの移行先 |
  | 6 | 傷病名基本名称（30 文字） | 名称（`display`） |
  | 8 | 傷病名省略名称（20 文字） | 名称の別の表記（レセプト用） |
  | 10 | 傷病名カナ名称（全角 50 文字） | 検索 |
  | 11 | 病名管理番号（8 桁） | 移行のたどり（項番 38 と対） |
  | 16・17 | ICD-10-1（2013）・ICD-10-2（2013） | 分類コード。1 は基礎疾患、2 は症状発現（仕様説明書の注 4） |
  | 19 | 単独使用禁止区分（01 は修飾語との組み合わせが必須） | 検索の結果に印。選んだときに修飾語を求める |
  | 22・23・24 | 収載・変更・廃止の年月日（廃止していないものは `99999999`） | 状態 |
  | 38 | 移行先病名管理番号 | 移行のたどり |

- 修飾語マスターは 19 項目。使う項目は、変更区分（1）、マスター種別（`Z` 固定、2）、修飾語コード（4 桁、3。0001〜7999 は接頭語、8000〜8999 は接尾語）、
  修飾語名称（7）、カナ名称（10）、収載・変更・廃止の年月日（14〜16）、修飾語管理番号（17）、修飾語交換用コード（18）、修飾語区分（19）
- 傷病名マスターと旧傷病名管理ファイルは、同じ並び（仕様説明書の注 1）。廃止年月日に使用期限を記録した病名は、旧傷病名管理ファイルに入る（注 5）
- 配られているファイルで確かめたこと（2026-11-29、令和 8 年 6 月 1 日の配布。`b_20260601.txt`・`hb_20260601.txt`・`z_20260601.txt`）:
  - Windows-31J（Shift_JIS）として全部読める。改行は CRLF。どの項目も `"` で囲まれ、項目の中に `"` もカンマも無い（3 ファイル 38,106 行の全部）
  - 項目の数は、どの行も 46（傷病名）・19（修飾語）。マスター種別は `B`・`Z`
  - 傷病名マスター 27,684 行の変更区分は 0・2・3・5（9 と 1 は無い）。廃止年月日は全部 `99999999`。病名管理番号の空の行は無い
  - 旧傷病名管理ファイル 8,032 行は、変更区分が全部 9。**病名管理番号は空**で、移行先があれば、移行先の傷病名コード（項番 4）と移行先病名管理番号（項番 38）がある。
    だから、廃止の病名は、傷病名コードでだけ引ける
  - 全件の配布（差分ではない）と見て扱う（傷病名マスターに変更区分 0 の行が全体の 99 % ある。推論）
- まだ確かめていないこと: 別紙 1-2「傷病名マスターの収載内容の変更等に関する取扱い」（仕様説明書 93 ページ）の中身、
  移行対応テーブルの並び（`b_ikou_20241220.pdf`）。ICD-11 の項目は、この仕様説明書の傷病名マスターに無い

### 4.3 名称とコードを書き換えない

利用の条件（診療報酬情報提供サービスの「利用上のお願い」）に従い、取り込みで名称とコードを書き換えない。
検索のために文字をそろえたもの（6 節）は、**別の列に足す**。`display` には、基本名称をそのまま返す。

### 4.4 表

migration で足す（G6 で承認。`db/migrate/20261129000001_create_terminology_tables.rb`）:

- `terminology_code_systems`: 種類（`disease`・`modifier`。種類ごとに 1 行）、マスターの版（配布の日付）、取り込んだ日時、取り込んだファイル（名前・SHA-256・行数）
- `terminology_concepts`: マスターの 1 行。種類、管理番号（病名管理番号・修飾語管理番号。廃止の病名は空）、名称、省略名称、カナ、検索用の列（6 節）、状態、
  収載・変更・廃止の年月日、移行先の傷病名コード、移行先病名管理番号、単独使用禁止区分、元の行（取り込んだまま）
- `terminology_concept_codings`: 体系とコードの組。病名 1 つに、病名管理番号・傷病名コード・病名交換用コード・ICD-10（2013）の 2 つ（役割 `icd10_1` 基礎疾患、
  `icd10_2` 症状発現）。修飾語は、修飾語管理番号・修飾語コード・修飾語交換用コード。どの体系のコードからでも同じ行に行き着く。ICD-11 は、組を足すだけで入る

### 4.5 版

- ローダーは、取り込む前に、ファイルの種別（マスター種別の `B`・`Z`）と並び（項目の数）を見分ける。合わなければ、何も入れずに止まる
- 版は、運用者が渡す（配布の日付。例 `2026-06-01`）。同じ体系の版を入れ直すときは、1 つのトランザクションで入れ替える
- 廃止の病名は消さずに残し、状態を「廃止」にする。`lookup` は、廃止の病名に移行先（コードと名称）を付けて返す。
  旧傷病名管理ファイルも、同じ表に、状態「廃止」で入れる

### 4.6 コード体系の URI（JP Core 1.2.0）

R-20261129-10 の G2。JP Core 1.2.0 の `JP_Condition_Diagnosis`（`https://jpfhir.jp/fhir/core/1.2.0/StructureDefinition-jp-condition-diagnosis.html`）と、
修飾語の拡張 `JP_Condition_DiseasePrefixModifier`・`JP_Condition_DiseasePostfixModifier`（`…/StructureDefinition-jp-condition-disease-prefix-modifier.html` ほか）の
ページの元の HTML で確かめた（2026-11-29）。コードでは `Terminology::Systems`（`app/lib/terminology/systems.rb`）。

| もの | URI |
|---|---|
| 病名管理番号（記録の軸） | `http://medis.or.jp/CodeSystem/master-disease-keyNumber` |
| 病名交換用コード | `http://medis.or.jp/CodeSystem/master-disease-exCode` |
| レセプト電算の傷病名コード | `http://jpfhir.jp/fhir/core/mhlw/CodeSystem/masterB-disease` |
| ICD-10（2013） | `http://jpfhir.jp/fhir/core/mhlw/CodeSystem/ICD10-2013-full` |
| 修飾語管理番号 | `http://medis.or.jp/CodeSystem/master-disease-modKeyNumber` |
| 修飾語交換用コード | `http://medis.or.jp/CodeSystem/master-disease-modExCode` |
| レセプト電算の修飾語コード | `http://jpfhir.jp/fhir/core/mhlw/CodeSystem/masterZ-disease-modifier` |

- 修飾語は、JP Core では `Condition.code` の拡張（前置・後置。値は CodeableConcept）。前置か後置かは、修飾語コードの範囲（0001〜7999 は接頭語、8000〜8999 は接尾語。仕様説明書）で分かる

## 5. つなぎ込み

- `Opt::InputKind.for` の導出に、「この欄の値集合を、用語サービスが引ける」を足す。引けるときは、新しい `input_kind`
  （例 `coded_lookup`。検索して選ぶ欄）。引けないとき（マスターを入れていない、値集合が結び付いていない）は、いまの `coded_free`・`coded_manual` のまま
  （`docs/backlog.md` 13 項の方針どおり。view・validator・builder は `input_kind` を読むだけ）
- ただし、`input_kind` は登録のときに 1 度だけ決まる（`app/lib/opt/input_kind.rb` の冒頭の注）。マスターを入れたあとで、すでに登録したテンプレートの欄をどうするか
  （入れ直す rake か、表示のときに決めるか）を決める（ゲート報告の G5）
- 保存は、`validate_code` を通った体系・コード・名称で DV_CODED_TEXT を組む（`terminology_id` は体系の名前、`code_string` は傷病名コード）
- どの欄に、どのマスターを結び付けるかは、2 節のとおり、いまの OPT からは決まらない（ゲート報告の G1）

## 6. 検索

- そろえる: カタカナとひらがな、全角と半角（英数、カナ）。NFKC に寄せ、ひらがなをカタカナにする。そろえた文字は、名称とカナの両方から作り、別の列に持つ
- 前方一致と部分一致。前方一致を先に並べ、そのあと部分一致
- 廃止の病名は、既定で出さない
- 単独使用禁止区分が 01 の病名には印を付ける（修飾語と組み合わせる）
- 速さ: SQLite の `LIKE` で始める。件数が足りなければ、別に考える（いまの計画には入れない）

## 7. やらないこと

- SNOMED CT、階層と包含（`subsumes`）、対応表の変換（`$translate`）、編集の画面、外への公開
- MEDIS の標準病名マスターと、その ICD-11 の準備版は、リポジトリにも fixture にも入れない
- 修飾語を付けた病名を 1 つのコードにまとめること（ゲート報告の G3 で決まるまで）

## 8. テストと切り方

- fixture: 傷病名マスターと修飾語マスターから抜き出した本物の行（数行ずつ）。ファイルの先頭のコメントに、出どころ（URL）と版（配布の日付）を書く（絶対規律 3）。
  抜き出しは、配られているファイルを実装の段で取ってから行う（計画の段では取りに行かない）。名称とコードは書き換えない
- 切り方（1 Issue = 1 PR。どれも TDD）:
  1. 表とローダー（並びの見分け、取り込み、版の入れ替え、廃止の扱い）
  2. `Terminology` の 3 つの操作と、検索のそろえ方
  3. FHIR の形の HTTP（3 つの操作）
  4. `Opt::InputKind` のつなぎ込みと、帳票の検索の入力
- どの段でも、マスターを入れていない状態の spec が、いまの動き（`coded_free`・`coded_manual`）のままであることを確かめる

## 9. 4 段: 検索して選ぶ欄（`skoba/anlage#369`、小林の指示 2026-12-25）

- `input_kind` に `coded_lookup` を足す。条件は、DV_CODED_TEXT を許し、ローカルの選択肢が無く、値集合の URI（`terminology:` を外したもの）を用語サービスが引けること
  （`Terminology.searchable?`: 扱う値集合で、マスターが入っている）。引けなければ、いまの `coded_free`・`coded_manual` のまま
- 入力は 2 つ: 名称（`values[<name>]`）とコード（`values[<name>__code]`、隠し欄）。体系は値集合から決まるので、送らない。候補は `$expand` から引く
- 名称を書き換えると、画面がコードを外す。名称とコードの組は、保存のときサーバが `validate_code` で確かめ、合わなければ保存しない
- 保存: コードがあれば DV_CODED_TEXT（`terminology_id` は体系の URI、`code_string` は病名管理番号、`value` は基本名称）。無ければ、DV_TEXT の代わりがある欄だけ DV_TEXT で保存する。
  無い欄は「候補から選んでください」
- マスターをあとから入れたとき（G5）: `terminology:load` の最後に、`coded_lookup` に変わる（変わらなくなる）欄を持つテンプレートだけを組み直し、変わった欄を出力する
- 廃止になった病名の記録を修正すると、`validate_code` が通らないので、移行先を選び直すまで保存できない（移行先の名称をエラーに出す）
- 含めない: 修飾語の組み合わせ（単独使用禁止の病名は、候補に印を付けるだけ）、ICD-10 を記録に残すこと（`$lookup` で引ける）
- 試験: 人間が作った `spec/fixtures/opt/jp_problem_list.opt`（sem_ver 0.3.1）で通す。病名は、値集合（`http://medis.or.jp/ValueSet/master-disease-keyNumber`）を指す DV_CODED_TEXT と
  DV_TEXT の両方。Archetype Designer では、値集合を指定した欄の「limit to list」を外すと両方が書き出される（外さなければ DV_CODED_TEXT だけ。同じテンプレートの 0.3.0 と 0.3.1 の比較、2026-12-26）。
  DV_TEXT の無い形は、その欄の代わりの型だけを減らして確かめる（`spec/support/disease_lookup.rb`）
