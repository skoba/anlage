# 変更履歴

Anlage は openEHR の参照実装である。値は合成で、患者は架空。実在の患者のデータを入れない（[既知の制限](docs/known-limitations.md)）。

## v0.3.0（2026-11-29）

前の版はタグ `v0.2.0`（2026-11-27）。この節は、`changelog.d/` の断片 60 件（PR ごとの変更履歴）をまとめたもの。
依存は openehr 2.9.0、openehr-rails 0.15.0、Ruby 4.0.10。

### 利用者に見える変更

#### 患者の画面

- 患者の画面に、プロブレムリスト、経過（数量の系列ごとの折れ線と表）、検査結果（分析名を行、日付を列にした表。2 点以上の行からグラフ）、
  依頼と紹介状を出す。グラフはサーバで描く SVG（#219、#220、#221）
- 数値で精度を作らない: 整数の値に小数点を付けない（148.0 → 148）。DV_QUANTITY の precision があれば、その桁で出す（#250）
- 「この患者の記録を AQL で引く」。問いに EHR ID を入れた状態で AQL 照会を開く（開いただけでは実行しない）（#210）
- イベントの時刻が日まで・月までの記録は、記録の開始時刻の日の列に出る（openehr-rails 0.15.0 から。帳票からの記録は当たらない。既知の制限 23）（#289）

#### 画面の定義（定義の組）

- 患者の画面は、画面の定義（`config/definitions/builtin/` の組み込みの定義）の部品の並びで出す。見た目と中身は変わらない（#281）
- 運用者が `ANLAGE_DEFINITION_BUNDLE` に定義の組を設定すると、患者の画面を、その組の動いている版で出す。版が無いとき、
  検査に通らないときは、既定の画面と理由の文。rake で版を動かす・戻すと、再起動なしで次の表示に届く（#283）
- 下書きの組を `?preview=<行の id>` で試しに表示できる（動いている画面は変わらない。ここから開いた帳票の保存は本当に保存されると画面の上に出す）。
  定義のボタンから開いた帳票は、保存のあと、ボタンの `then` の画面に進む（#294）
- 定義の組の画面 `/definitions`（読むだけ）: 組と版の一覧、いまのテンプレートでの検査の結果、遷移の図、前の版との差分、下書きの「試しに表示」（#296）
- 定義の組を登録する表（`definition_bundles`。migration で足す）。`demo:reset` は登録した組も消す（#277）
- 運用者・定義を書く人向けの rake: `definitions:lint`（検査 D1〜D8）、`definitions:context`（生成 AI に渡す材料。記録・ID・コード・OPT は入れない）、
  `definitions:diagram`（遷移の図、Mermaid）、`definitions:register`・`activate`・`restore`・`list`（#257、#259、#260、#279）。
  記録を引く部品には `from` が要る（全体から引くなら `from: { auto: true }`。無ければ検査のエラー）（#281）。
  認証が無いあいだ、定義の組の書き込みは rake だけ

#### 検索とクエリビルダー

- 並べ替え（表示する項目から 1 つと、昇順・降順。AQL に `ORDER BY`）。数値・文字列・日時の項目で使える。版をまたいで引くときは使えない（#242）
- 「文で問う」（自然言語から AQL）。**既定はオフ**。運用する人が `ANLAGE_LLM` で選ぶ: `recorded`、`anthropic`（Claude API）、`openai`（同じ形の口。
  `ANLAGE_LLM_BASE_URL`）、`local`（同じ機械の Ollama）、`lmstudio`（同じ機械の LM Studio）。外の API を呼ぶのは、鍵とモデルを与えたときだけ。
  1 日の呼び出しの上限 `ANLAGE_LLM_DAILY_CALL_LIMIT`（既定 100）。URL `POST /queries/ask`（#224、#228、#231、#234、#238、#245、#268）。
  外の API のアダプタ（anthropic・openai）は、偽のクライアントの spec だけで、実際の API ではまだ確かめていない

#### API

- 記録を FHIR の Observation と Condition で読める（`/openehr/fhir/Observation`・`/openehr/fhir/Condition`、`subject` で絞る）。
  facade が記録に無い値を置くところは既知の制限 24（#273。既知の制限 19 の解消）
- openehr REST が、記録の context（start_time、setting）と category を返す。記録した日時の文字が REST・FHIR にそのまま残る（openehr-rails 0.15.0。#289）
- Postman のコレクションに「患者 ID から EHR を引く」（応答の EHR ID が環境の `ehr_id` に入る）と、Observation・Condition の要求（#272、#273）

#### 依存

- openehr 2.6.1 → 2.9.0（日時の `ORDER BY` が月末でも正しい順。既知の制限 20 の解消）（#248）
- openehr-rails 0.11.0 → 0.12.0 → 0.14.1 → 0.15.0（#210、#255、#289）
- gem `anthropic` を足した（起動のときには読み込まない）（#234）

### 開発者向けの変更（画面・保存・API は変わらない）

- 見た目の基準 `docs/design/visual-guidelines.md`、色の CSS 変数（`tokens.css`）と部品（`components.css`）（#218）
- 自然言語から AQL の、接地あり・なしの測定（`rake evaluation:grounding`、`rake evaluation:search_coverage`、測る前の取り決め、問いの文 37）と、
  手元のモデル（qwen3:4b）での記録、説明の確かめの報告と測定の結果のまとめの骨組み（`docs/nl-grounding-results.md`）（#249）
- spec: 追跡しているファイルに競合の印が無いこと（#263）、XML の fixture が整形式であること（#284）、README と追跡している文書が空でないこと
- 開発機の道具: WSL から Windows 側の LM Studio への中継 `script/lmstudio_relay.rb`（#286。アプリは読み込まない）

### 文書

- README を英語を主にした（`README.md`。日本語は `README.ja.md`。空になっていたのを戻した）。`docs/nl-query.md`（英語）と `docs/nl-query.ja.md`
- 計画書: 患者の画面（U1）、定義の層、画面の定義の登録（D-3・D-4）、記録を FHIR で読み出す道、自然言語から AQL（S4）、記録の時刻帯（#291。実装は openehr-rails の次の版のあと）
- 帳票のロジックの方針: いまは YAML の軽い定義、GDL2 が普及した時点で乗り換える
- 既知の制限 20〜24 を足した（20 は解消）
- `CLAUDE.md` に、commit とマージの前に差分の削除を見る決まり
- v0.2.0 の変更履歴に、断片の運用の前に入った変更（#65 の依存の更新、#73 の Chrome 158 のつなぎ）を書き足した
- 定義の育て方の手引きの骨組み `docs/definitions/README.md`（英語）・`README.ja.md`（#306）
- 受け入れの台本 `docs/demo/acceptance-v0.3.0.md` と、まっさらな Docker で通した記録 `docs/reports/acceptance-v0.3.0-log.md`（#305）

## v0.2.0（2026-11-27）

前の版はタグ `v0.1.0-jcmi46`（2026-11-18、医療情報学連合大会のチュートリアルで動いた版）。
この節は、`changelog.d/` の断片（PR ごとの変更履歴）と、断片の運用の前に入った変更（#65、#73）をまとめたもの。依存は openehr 2.6.1、openehr-rails 0.11.0、Ruby 4.0.10。

### 利用者に見える変更

#### 患者とカルテ記録

- 患者（EHR）の画面（`/patients`）。患者 ID を入れると EHR が 1 つできる。患者は患者 ID と名前空間 `anlage` だけを持つ（#130）
- いまの患者を選ぶ（「この患者を選ぶ」「選択を外す」。選択はセッションに持つ）（#134）。帳票の保存は、いまの患者の EHR に結び付く（#136）。
  患者を選ばないと保存できない（帳票に注記が出て、保存のボタンが出ない。POST は 422）（#161）
- 患者の画面に、その患者の EHR の記録をすべて、記録日の新しい順に出す。テンプレートが登録されていない記録は、閲覧だけの画面
  （`GET /patients/:id/records/:uid`）で項目の名前と値を見られる（#182）
- 患者の画面の EHR ID の横に「EHR ID を写す」（押すとクリップボードに入る）（#192）
- カルテ記録の修正（同じ uid の新しい版。「版の履歴」。`GET /compositions/:id/edit`、`PATCH /compositions/:id`）（#138）と、
  論理削除（`DELETE /compositions/:id`。削除した記録は一覧・患者の画面・AQL の結果から外れる）（#140、#177）
- カルテ記録の画面に「記録の中身」。帳票と同じ入れ子の見出しとラベルで、値のある項目を読める。古い版はその版の値。
  帳票に読み戻せない記録は、名前と値の表（#191）

#### 帳票と保存

- 帳票の入力欄を、ルート（SECTION → ENTRY → 埋め込み CLUSTER）ごとの入れ子の枠にまとめ、テンプレート上の名前を見出しにした（#119）
- 同じアーキタイプの複数ルートを区別し（2 つめ以降の項目名に `_2`・`_3`）、jp_referral（診療情報提供書）を帳票から保存できるようにした（#117、#80、#30）。
  紹介先医療機関の項目に紹介元の名前が付いていたのを直した
- 必須の規則を「入れ物を書くなら必須」に改めた（任意の枠の中の必須は「※」。帳票全体が空なら保存しない）（R-20261125-1）
- openehr-rails 0.9.0 で、ENTRY の protocol の要素も帳票の項目になる（ProblemList に「最終更新日」）（#111）
- 保存する Composition の形を直した: ルートの `archetype_node_id` と `archetype_details`（#54）、`terminology_id` の値（#86）、
  `category` の表示とコード（#87）、ノードの名前をテンプレートの用語から（#109）、`context/start_time`（保存した時刻。修正と削除の版は元の時刻を引き継ぐ）（#146）。
  保存済みの記録は変えない
- OBSERVATION を含む記録が、保存から 1 秒たつと修正できなくなっていたのを直した（#171）
- 取り込んだ記入済みの帳票で、自由記述の傷病名が空欄になっていたのを直した（#82）

#### テンプレート

- テンプレートの詳細（`GET /templates/:template_id`）と版の履歴（`GET /templates/:template_id/versions/:version`）（#98）、
  2 つの版の差分（項目とパスカード。`GET /templates/:template_id/diff`）（#100）
- FHIR プロファイルへのリンクを、カルテ記録の画面からテンプレートの詳細に移し、すべてのプロファイルを並べた（#102）
- openehr-rails 0.10.0 で、FHIR プロファイルの id と URL がテンプレートで修飾された形になった
  （例 `/fhir/r5/StructureDefinition/openehr-problemlist-evaluation-problem-diagnosis-v1`）（#146）

#### 検索とクエリビルダー

- クエリビルダー（`/queries/new`）。パスカードを探して表示する項目と条件に足すと AQL が組まれ、検査（リンタ）を通してから実行される（S2）。
  条件は数値比較、値集合のコード（「未記入を含む」）、日付の範囲、文字列、「範囲の外」、「または」でつなぐ
- 「版をまたいで引く」（`config/version_mappings.yml` のレビュー済みの行。血圧の収縮期・拡張期の v1・v2 が有効）（#154）
- 出所の列は記録の template_id（「テンプレートも表示する」、列の見出し「テンプレート」）（#183）
- パスカード検索: 別名表（`config/search_aliases.yml`。レビュー済みの行だけ）と、別名で出たときの理由の表示、
  特定できない語の案内（#152）。score に当たった項目の重みを入れた（#127）。同点の並びを登録順によらず一定にした（#122）

#### 画面と運用

- 画面を左ナビと作業面の 2 列にした。AQL 照会（engine の画面）にも同じナビが出る（#95）
- どの画面にも、ナビの先頭に参照実装の警告（「参照実装です。認証がありません。…」）（#162）
- 任意の Basic 認証（`ANLAGE_BASIC_AUTH_USERNAME` と `ANLAGE_BASIC_AUTH_PASSWORD` を両方与えたときだけ。`/up` にはかからない）（#163）。
  与えたときは、production でも engine（AQL 照会・FHIR・openEHR REST）を開ける（#174）
- Docker のイメージがビルドできなかったのを直した（`libffi-dev`）。README に「動かし方」（#142）
- `ANLAGE_ALLOW_DEMO_RESET=1` を与えたときだけ、production（Docker）でも `rake demo:reset` を実行できる（#168）
- 初期データ（`rake demo:reset`）: 架空の患者 9 人（DEMO-01〜09）、84 件（#144、#179。血液内科への紹介の例を含む）
- API を Postman で試すコレクション（`docs/demo/postman/`。FHIR 2 件、openEHR REST 3 件）（#193）

#### 依存

- openehr 2.4.3 → 2.6.1、openehr-rails 0.8.0 → 0.11.0（#90、#111、#146、#177）、Ruby 4.0.7 → 4.0.10。AQL でコード値・イベント時刻・name 述語・
  template_id に届き、削除した記録が AQL から外れる（既知の制限 13・18 の解消）
- セキュリティの勧告（bundler-audit。15 gem・60 件）を解消するため、依存を更新した: addressable、bootsnap、crass、loofah、msgpack、net-ssh、
  nokogiri、puma、rack、rails、rails-html-sanitizer、rspec-rails、selenium-webdriver、solid_queue、sqlite3（#65。記録は `docs/reports/security-updates-log.md`）

### 開発者向けの変更（画面・保存・API は変わらない）

- 評価 v2（`rake evaluation:run`。card と aql の 2 種の問い、レビュー済みのゴールド、S2 の経路、版をまたぐ問い、負例だけの問い）。
  まとめは `docs/evaluation-summary.md`
- AQL のリンタ `QueryBuilder::Linter`
- 実ブラウザの spec が Chrome 158 で落ちる件（Capybara 3.40.0 の後始末が origin `*` を送る）のつなぎ: `spec/support/capybara_chrome_storage_reset.rb`。
  CI に Chrome と chromedriver の版を出す（#73。つなぎを消す条件は #74）
- テンプレートの用語を openehr 2.5.0 の `CArchetypeRoot#term_definitions` から取り、XML の読み直し（`Opt::TemplateTerms`）を撤去した（#104）

### 文書

- 既知の制限の一覧 `docs/known-limitations.md`（認証が無い、日付の表示は日本時間に固定、FHIR の Observation は anlage では 0 件、など）
- 受け入れの台本 `docs/demo/acceptance-v0.2.0.md` と、まっさらな Docker で通した記録 `docs/reports/acceptance-v0.2.0-log.md`（#173）
- 設計書と計画書（`docs/design/`）、上流の候補（`docs/upstream-candidates.md` 29〜31 項）
