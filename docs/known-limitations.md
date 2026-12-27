# 既知の制限（v0.2.0 の準備、2026-11-25）

Anlage は openEHR の**参照実装**で、診療の現場で使うための製品ではない。下は、main（`e003f5f` 時点）で実測した制限の一覧。
各項目に、根拠（ファイル・Issue・上流候補）を付けた。直す予定のものは Issue か `docs/upstream-candidates.md` にある。

## 使う前に知っておくこと

| # | 制限 | 根拠 |
|---|---|---|
| 1 | **既定では、認証と認可が無い。** 設定を与えなければ、画面を開ける人は誰でも、全患者・全記録を見て、作り、修正し、削除できる。実在の患者のデータを入れない。環境変数で、全体の Basic 認証（README の「任意の Basic 認証」）か、ID 基盤でのログイン（OIDC。2026-12-26、`skoba/anlage#376`）のどちらかをかけられる。OIDC では職員ごとに役割（閲覧、記録、管理）を付けられる。ログインして保存した版には、職員が作成者と変更者として残る（ログインなしで保存した版は `unknown`）。閲覧の記録、代行入力と確定、API のトークン認証は無い | `docs/design/basic-auth-plan.md`（`skoba/anlage#163`）、`docs/design/oidc-login-plan.md`（`skoba/anlage#376`）、`lib/auth/` |
| 2 | 患者は患者 ID（と名前空間 `anlage`）だけを持つ。氏名・生年月日などの患者マスタ（PARTY）は無い | `docs/design/m3-plan.md` 7.2。openehr-rails 0.9.0 に PARTY のモデルが無い |
| 3 | （解消。2026-11-26、`skoba/anlage#161`）患者を選ばないと帳票を保存できない。番号はほかの項目の参照のために残す。#161 より前に保存した、患者に結び付かない記録は、そのまま残る | R-20261126-2 の 5、`docs/design/m3-plan.md` 7.5 の問い 4 |
| 4 | データベースは SQLite で、1 台で動かす前提。Docker のイメージは TLS の設定（`assume_ssl`・`force_ssl`）を切ってある。外に出すなら TLS を終端するプロキシの後ろに置く | `config/database.yml`、`config/environments/production.rb:28-31` |
| 5 | 画面の文言は日本語だけ | `docs/demo/ui-vocabulary.md` |
| 5a | テンプレートの項目名は OPT の言語のまま。patient_blood_pressure（英語の OPT）の項目は、パスカード検索で日本語（例「収縮期」）では引けず、英語（「Systolic」）で引ける | `spec/fixtures/opt/patient_blood_pressure.opt`（`docs/demo/opt-catalog.md`）。受け入れの台本 G2（`docs/reports/acceptance-v0.2.0-log.md`） |
| 5b | （解消。2026-12-03、`skoba/anlage#346`、R-20261129-1）日付の表示が日本時間に固定だった件。時刻帯は設定 `ANLAGE_TIME_ZONE`（既定は `Asia/Tokyo`）で決め、記録の時刻を書くときも、日付を出すときも、これを使う。動いている時刻帯は、患者の画面の「日付の時刻帯」に出る。番号はほかの項目の参照のために残す | `config/application.rb` の `config.time_zone`。`app/helpers/patients_helper.rb` の `recorded_date`。`spec/requests/record_time_zone_spec.rb` |
| 6 | 用語マスター（ICD-10 対応標準病名マスターなど）は同梱しない。用語サービスにもつないでいない | CLAUDE.md 絶対規律 6（コンテンツ防火壁） |
| 6a | Docker（production）では、Basic 認証を与えないと、openehr-rails の engine（AQL 照会の画面、`/openehr/fhir`、`/openehr/v1`）が 403 を返す（gem の既定）。与えれば使える | openehr-rails 0.10.0 `app/controllers/openehr_rails/application_controller.rb:20-26`、`config/initializers/openehr.rb`（`skoba/anlage#174`） |
| 6b | Docker（production）で Basic 認証を与えずに起動すると、engine の画面と API は 403 になるが、anlage の画面（患者、帳票、カルテ記録、パスカード検索、クエリビルダー）は認証なしで開いたままになる。README の Docker の手順は、Basic 認証を与える形を先に書いている | `config/application.rb`（`OptionalBasicAuth` は両方の環境変数があるときだけかかる）。R-20261126-7 の統括の読み直し |

## 帳票と保存

| # | 制限 | 根拠 |
|---|---|---|
| 7 | 値集合の無い「コード化必須」の項目は、system と code の手入力になる（用語サービスが無いため）。実物の OPT での確認はまだ | `app/lib/opt/form_validator.rb` の `coded_manual_error`、Issue #82 |
| 8 | INSTRUCTION の ACTIVITY は `action_archetype_id` が既定値の `/.*/` で、timing を持たない | `app/lib/opt/composition_builder.rb` の `DEFAULT_ACTION_ARCHETYPE_ID`、Issue #30 |
| 9 | 必須の規則は「入れ物を書くなら必須」。入れ物の下限が 1 以上になる実物の OPT はまだ無く、その場合の判定は合成の spec でだけ確かめた | `docs/design/required-rule.md` |
| 10 | 登録済みのテンプレートの web_template は登録の時点で固定される。版を上げたあとに新しい規則（必須の規則・入れ物の情報など）を効かせるには `rake templates:rebuild_web_template` が要る | `lib/tasks/templates.rake` |
| 11 | 帳票の「実行時の振る舞い」（BMI の自動計算など）は `config/form_behaviors.yml` の安全な式だけ（いまは YAML の軽い定義を優先し、GDL2 が普及した時点で乗り換える。R-20261127-16） | `config/form_behaviors.yml`、`docs/ideas-2027.md` |

## カルテ記録の修正と削除

| # | 制限 | 根拠 |
|---|---|---|
| 12 | 読み戻して組み直すと内容が変わる記録は修正できない。いまは jp_referral（INSTRUCTION、多段の CLUSTER、同じアーキタイプの 2 つめの ENTRY を読み戻せない） | `app/lib/opt/composition_editability.rb`、Issue #30 |
| 13 | （解消。2026-11-26、`skoba/anlage#177`）openehr-rails 0.11.0 で、削除した記録は AQL の結果と engine の EHR の画面から外れる。番号はほかの項目の参照のために残す。REST の GET で削除済みの記録の本文が返るのは gem の既知の制限（openehr-rails #85） | `docs/upstream-candidates.md` 28 項、`spec/requests/record_delete_spec.rb` |
| 14 | 削除の取り消し、版の巻き戻し、EHR の削除は無い | `docs/design/m3-plan.md` 7.6 |
| 12a | （解消。2026-11-26、`skoba/anlage#182`）患者の画面の行は、記録日（context/start_time）の新しい順に並び、記録日を出す。番号は残す | `app/views/patients/show.html.erb` |
| 12b | テンプレートを登録していない記録（初期データの紹介状。RM の側にだけ入る）は、カルテ記録一覧（`/compositions`）に出ない。患者の画面には出る（閲覧だけ。skoba/anlage#182） | `app/controllers/compositions_controller.rb` の `index`（原本の `compositions` から引く） |

## AQL と検索

| # | 制限 | 根拠 |
|---|---|---|
| 15 | AQL は最新の版だけを引く。`VERSION`・`ALL_VERSIONS` などの FROM は使えない | openehr-rails 0.9.0 `lib/openehr_rails/aql/query_validator.rb:21` |
| 16 | canonical のデータが混ざると、埋め込みの C_ARCHETYPE_ROOT のパスが AQL で合わないことがある | Issue #7 |
| 17 | パスカード抽出のレポート（未翻訳の疑いなど）は画面に出ない | Issue #13 |
| 18 | （解消。2026-11-26、`skoba/anlage#177`）openehr 2.6.1・openehr-rails 0.11.0 で `c/archetype_details/template_id/value` に AQL が届く。デモクエリ 5 は template_id で並記する。番号は残す。クエリビルダーの「文書名も表示する」と評価のゴールド a003 は、Composition 名（`c/name/value`）のまま（引く側と人間の判断） | `docs/upstream-candidates.md` 25 項、`spec/demo/cross_template_query_spec.rb` |
| 19 | （解消。2026-11-28、openehr-rails 0.14.1 と `OpenehrRails::Fhir.template_source`。R-20261127-30・R-20261128-1）FHIR の facade（`/openehr/fhir/Observation`・`Condition`）が、anlage が実行時に登録したテンプレートの記録を見ず、いつも 0 件だった件。いまは、動いているテンプレート（template_id ごとに 1 つ）を `config/initializers/openehr.rb` で渡し、初期データの Observation と Condition が出る。facade が出す値の決まりは 24。engine の `/openehr/fhir/StructureDefinition/:id` は gem の `OpenehrTemplate` を引くので、いまも 404（プロファイルは anlage の入口 `/fhir/r5/StructureDefinition/:id`）。番号はほかの文書の参照のために残す | `spec/requests/fhir_runtime_records_spec.rb`（つなぐ前は 3 件とも 0 件で落ちた）。openehr-rails 0.14.1 `lib/openehr_rails/fhir/template_source.rb`（読み取り越境、`v0.14.1` = `51977db`） |
| 20 | （解消。2026-11-27、openehr 2.9.0 への版上げ。R-20261127-20 の 1）日時（DV_DATE_TIME）の順序が月末で逆になる件（openehr 2.6.1 の `magnitude` が 1 年を 365.24 日、1 か月を 30.42 日として数えていた）。日時そのものに `>=` などを付けた条件の例外は、残るので 22 に分けた。番号はほかの文書の参照のために残す | openehr-ruby の Issue #117（2.9.0 で修正）。`spec/lib/aql_date_time_order_spec.rb`（openehr 2.6.1 で 3 件とも落ち、2.9.0 で通る）。クエリビルダーの「日時の項目での並べ替えは、まだ使えない」の文言はこの番号を指している（引く側の R-20261127-32 で使えるようにする） |
| 21 | （患者の画面 U1 で入る）検査の値の系列は、分析名（LabResultReport の at0024）の文字列が完全に同じものだけを 1 つにまとめる。分析名は自由記述なので、表記がゆれる（「HbA1c」と「ＨｂＡ１ｃ」など）と系列が分かれる。本来は、コード（用語。例: JLAC）で分ける | `docs/design/u1-patient-chart-plan.md` の「承認と回答」1。R-20261127-13 |
| 22 | （解消。2026-11-29、openehr 2.10.0 への版上げ。skoba/anlage#311、R-20261128-16 の 3）AQL 照会に手で書く問いで、日時そのもの（DV_DATE_TIME）に `>=` などを付けた条件（`WHERE c/context/start_time >= "2026-02-01T00:00:00Z"`）が、実行時の例外（`NoMethodError: undefined method 'magnitude' for an instance of String`）になった件。2.10.0 では、日時そのものも `…/value` も、書かれた成分で比べる（日付だけの文字とも比べられる。時刻帯は両方に書いてあるときだけ使う。`…/value` は文字列の比較ではなくなった。openehr-ruby#135）。番号はほかの文書の参照のために残す | openehr-ruby の Issue #134・#135（2.10.0 で修正。History.txt の 2.10.0 の節を読み取り越境で読んだ、openehr-ruby `v2.10.0` = `b398d56`）。`spec/lib/aql_date_time_where_spec.rb`（openehr 2.9.0 では 2 examples, 2 failures、NoMethodError） |
| 23 | （大部分は解消。2026-12-03、`skoba/anlage#346`、R-20261129-1）部分的な日時を OBSERVATION のイベントの時刻として保存した記録が、患者の画面で、記録の開始時刻（context の start_time）の日の列に出ていた件。いまは、日までの値はその日の列、月まで・年までの値は、書かれた値のままの列（`2026-03`・`2026`。1 日に寄せない）に出る。グラフと並べ替えの位置は、その値が表す範囲のいちばん早い時点。時刻帯の無い値（`2026-03-01T09:30:00`）と日までの値は、設定した時刻帯（`ANLAGE_TIME_ZONE`）で読む（gem の並べ替えと比較は UTC として読む。openehr-rails 0.14.1 から）。**残り**: 時までの値（`2026-03-01T09`）は読めず、これまでどおり記録の開始時刻の日の列に出る。anlage の帳票はイベントの時刻を入力させない（保存した時刻か、サンプルデータの記録日を入れる。`Opt::CompositionBuilder` の `recorded_at`）ので、帳票からは当たらない | `app/lib/opt/recorded_time.rb` の `column`。`spec/lib/opt/recorded_time_spec.rb`、`spec/requests/patient_chart_spec.rb` の「日までの値」「月までの値」「年までの値」の例。openehr-rails の Issue #121（0.15.0）、#109（0.14.1） |
| 24 | FHIR の facade（`/openehr/fhir/Observation`・`Condition`）が出す値のうち、記録に無いもの・FHIR の決まりに合わないもの: Condition の `clinicalStatus` は facade が置く（問題・診断のアーキタイプに臨床の状態が無いので、解決の日時〔at0030〕が無ければ `unknown`、あれば `inactive`）。`verificationStatus` はアーキタイプの at-code（例 `at0076`「確定」、system `local`）のままで、R5 の `condition-ver-status` に合わない。数量は記録の数のまま（`148.0`。患者の画面の表示の決まり〔精度を作らない〕は効かない）。INSTRUCTION（依頼と紹介状）は、どのリソースとしても出ない。facade は書き込み（`POST /openehr/fhir/Observation`）を、実行時に登録したテンプレートでは 422 で断る | openehr-rails 0.14.1 の README「Condition: values the facade sets, and known limitations」「Templates registered at runtime」（読み取り越境、`v0.14.1` = `51977db`）。初期データでの実測（2026-11-28）: DEMO-01 の Condition 3 件、Observation 26 件。Observation の日時は `effectiveDateTime`（例 `2026-01-15T00:00:00Z`）、Condition の発症日は `onsetDateTime`（`2018-04-01`）で、どちらも FHIR の dateTime の形 |
| 25 | 時刻帯の設定（`ANLAGE_TIME_ZONE`、既定は `Asia/Tokyo`。2026-12-03、`skoba/anlage#346`）より前に保存した記録は、時刻が UTC の `…Z` で書かれたまま残る（移行しない。原本の文字を書き換えない）。時点は同じなので、並べ替えと、時刻帯つきの値どうしの比較は変わらない。日付だけの条件（`c/context/start_time >= '2026-03-01'`）は、書かれた文字の日付で比べるので、`…Z` の記録は UTC の日付で当たる（日本の朝 9 時より前の記録は、前の日に入る）。あとで `ANLAGE_TIME_ZONE` を変えたときも同じで、すでに保存した記録は、書いたときのオフセットのまま残る。サンプルデータは `demo:reset` で作り直すと、新しい書き方になる | `docs/design/record-time-zone-plan.md` 3.3 節・4 節の実測（R-20261129-1 の 1 の 3: 移行しない）。`spec/requests/record_time_zone_spec.rb` |
