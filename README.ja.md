# Anlage（日本語）

[English](README.md) | 日本語

> **参照実装です。認証がありません。実在の患者のデータを入れないでください。外から届く場所で動かさないでください。**
> (This is a reference implementation without authentication. Do not enter real patient data, and do not expose it to an untrusted network.)

## Anlage(原基)とは

**臨床モデル（OPT）を置くと、コード生成もサーバ再起動もなしにEHRが動き出す。**

Anlageは、openEHR仕様に基づくEHRの参照実装である。

## 何を達成しようとしているか

Anlage（原基）は、すべての EHR の原基になることを目指す。臨床のモデル（openEHR のアーキタイプとテンプレート）の上に、
ロジック、画面と流れ、利用者の層を、どれも**定義**として持ち、**実行時に置く**。コードを生成せず、サーバを止めずに、
定義を置いた瞬間に EHR が形を変える。

いま動いているのは、その最初の層: Operational Template を置くと、帳票・検証・保存・AQL・FHIR のプロファイルが立ち上がる。
次は、患者を開くとカルテに見える画面（定義が無くても既定の画面が立ち上がり、定義で上書きできる）と、テンプレートと一緒に置くロジック。

4層構成で成り立つ: `openehr-ruby`（RM/AMの純Rubyライブラリ）→
`openehr-rails`（Rails統合層・RM永続化・AQL）→
`openehr-rails-startup`（アプリケーション生成器）→ **Anlage**（本リポジトリ、
生成された参照実装そのもの）。

将来的には、CKM（Clinical Knowledge Manager）で統制された臨床知識を意味基盤
として、OPTから抽出した意味索引（パスカード）を通じた検索、さらにLLMの
接地（grounding）先として使えるところまでを見据えている——ただしこれは
**将来形**であり、以下の「今どこまで動くか」とは明確に区別する。

## 今どこまで動くか（実測ベース）

以下は`spec/`のテストまたは`docs/evidence/`のスクリーンショットで裏付けが
取れているものに限る。

- **OPTドロップ→フォーム生成・検証・保存**: OPTを投入すると、フォームが
  動的に構築され、送信値の検証・保存が行われる
  （[`app/lib/opt/form_validator.rb`](app/lib/opt/form_validator.rb)、
  [`app/lib/opt/composition_builder.rb`](app/lib/opt/composition_builder.rb)、
  [`spec/lib/opt/composition_builder_spec.rb`](spec/lib/opt/composition_builder_spec.rb)）
- **FHIR R5ファサード**: 登録済みテンプレートをFHIR形式で公開する
  （[`app/controllers/fhir/`](app/controllers/fhir/)）
- **パスカード抽出（スキーマv1）**: OPT投入時に全ノードから意味索引カードを
  抽出する（[`docs/design/pathcards-schema-v1.md`](docs/design/pathcards-schema-v1.md)、
  [`docs/demo/opt-catalog.md`](docs/demo/opt-catalog.md)）
- **AQL照会**: シード経路とフォーム保存経路から
  `OpenehrRails::Rm::CompositionCommitter`経由でRMグラフへ投入したCompositionを
  AQLで照会できる
  （[`spec/demo/aql_queries_spec.rb`](spec/demo/aql_queries_spec.rb)、
  [`spec/requests/compositions_spec.rb`](spec/requests/compositions_spec.rb)、
  [`docs/demo/aql-queries.md`](docs/demo/aql-queries.md)）。RMグラフがAQLの権威ストアで、
  Anlageの`compositions`テーブルはarchival・原本表示専用の非権威ストアである。
  既知の到達性の
  制約（コード値WHERE・イベント時刻WHEREが現行AQLエンジンでは不可）は
  [`docs/upstream-candidates.md`](docs/upstream-candidates.md) 10・11項参照。
- **デモクエリのspec化**: 会話記録に依存しない、実行可能な形でのデモクエリ4本
  （[`docs/demo/aql-queries.md`](docs/demo/aql-queries.md)）
- **SECTION・INSTRUCTION・複数ルートを持つテンプレートの保存**: 診療情報提供書（jp_referral）を帳票から保存し、
  紹介先医療機関と傷病名を AQL で引ける（[`spec/system/demo_referral_spec.rb`](spec/system/demo_referral_spec.rb)）。
  必須の規則は「入れ物を書くなら必須」（[`docs/design/required-rule.md`](docs/design/required-rule.md)）
- **テンプレートの管理**: 詳細・版の履歴・2 つの版の差分（項目とパスカード）
  （[`spec/requests/template_detail_spec.rb`](spec/requests/template_detail_spec.rb)、
  [`spec/requests/template_diff_screen_spec.rb`](spec/requests/template_diff_screen_spec.rb)）
- **患者（EHR）とカルテ記録**: 患者を作って選び、保存した記録をその EHR に結び付ける（患者を選ばないと保存できない）。記録の修正（openEHR の版）と
  論理削除（[`spec/requests/patients_spec.rb`](spec/requests/patients_spec.rb)、
  [`spec/requests/records_to_ehr_spec.rb`](spec/requests/records_to_ehr_spec.rb)、
  [`spec/requests/record_versions_spec.rb`](spec/requests/record_versions_spec.rb)、
  [`spec/requests/record_delete_spec.rb`](spec/requests/record_delete_spec.rb)）
- **パスカード検索とクエリビルダー**: 項目を言葉で探し、表示する項目と条件を選ぶと AQL が組まれ、検査を通してから実行される
  （[`docs/design/s2-query-builder-plan.md`](docs/design/s2-query-builder-plan.md)）。並べ替え（数値・文字列・日時）。
  運用する人がオンにしたときだけ、日本語の問いから選択を作る「文で問う」（LLM。既定はオフ。[`docs/nl-query.ja.md`](docs/nl-query.ja.md)）
- **患者の画面**: プロブレムリスト、経過（数量の折れ線と表）、検査結果（分析名を行、日付を列にした表とグラフ）、依頼と紹介状
  （[`spec/system/patient_chart_spec.rb`](spec/system/patient_chart_spec.rb)）
- **画面の定義（定義の組）**: 患者の画面の部品の並びを YAML の定義で決める。rake で検査・登録・動かす・戻す、`?preview=` で下書きを試しに表示、
  `ANLAGE_DEFINITION_BUNDLE` で使う組を選ぶ。`/definitions` は読むだけ。手引き: [`docs/definitions/README.ja.md`](docs/definitions/README.ja.md)

できないこと・気を付けることは [`docs/known-limitations.md`](docs/known-limitations.md)（**認証が無い**ので、実在の患者のデータを入れない）。

## 動かし方

### 開発機（Ruby 4.1.0）

Anlage は、[`.ruby-version`](.ruby-version) に書いた版（4.1.0。`Dockerfile` は、Docker Hub に `ruby:4.1.0-slim` が出るまで 4.0.10）で動かす。
方針は gem（`openehr`・`openehr-rails`）と同じ: 対応するのは Ruby 3.3・3.4・4.0・4.1 の系列。
3.3・3.4・4.0 は、2026-11-18 のセキュリティ修正の版（3.3.14・3.4.13・4.0.10）以降。3.2 以前はサポート外。

```sh
bundle install
bin/rails db:prepare
bin/rails server          # http://localhost:3000
bundle exec rspec         # テスト（system spec に Chrome が要る）
```

### Docker

イメージは本番用の設定（`RAILS_ENV=production`）。`config/master.key` が無くても、`SECRET_KEY_BASE` を渡せば起動する。
データ（SQLite）は `/rails/storage` に置かれるので、volume にする。
Basic 認証（下の「任意の Basic 認証」）を与えて起動する形を、先に書く。

```sh
docker build -t anlage .
docker run -d --name anlage -p 8080:80 \
  -e SECRET_KEY_BASE=$(openssl rand -hex 64) \
  -e ANLAGE_BASIC_AUTH_USERNAME=demo -e ANLAGE_BASIC_AUTH_PASSWORD='<長いパスワード>' \
  -v anlage-storage:/rails/storage anlage
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8080/up                                 # 200（/up に認証はかからない）
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8080/patients                          # 401
curl -s -o /dev/null -w "%{http_code}\n" -u demo:'<長いパスワード>' http://localhost:8080/patients   # 200
```

初期データ（fixture のテンプレート 5 本と、架空の患者 9 人・84 件のサンプル）を入れるときは、
**全データを消して入れ直す**操作（登録した定義の組も消え、患者の画面は既定の画面に戻る）なので、環境変数で明示する:

```sh
docker exec -e ANLAGE_ALLOW_DEMO_RESET=1 anlage bin/rails demo:reset
```

http://localhost:8080/ を開き（利用者名 `demo` とパスワードを入れる）、テンプレートの画面に OPT を取り込む。試しの OPT は
[`spec/fixtures/opt/`](spec/fixtures/opt/)（出所は [`docs/demo/opt-catalog.md`](docs/demo/opt-catalog.md)）。

**文で問う（LLM）は、既定でオフ。** クエリビルダーは、日本語の問いから、LLM で「表示する項目」と「条件」を選べる
（AQL を組んで検査するのは Anlage）。外の API を呼ぶのは、次が**すべて**そろったときだけで（鍵だけではオンにならない）、
呼び出すたびに費用がかかる:

```sh
  -e ANLAGE_LLM=anthropic -e ANLAGE_LLM_MODEL='<モデルの ID>' -e ANTHROPIC_API_KEY='<鍵>' \
  -e ANLAGE_LLM_DAILY_CALL_LIMIT=100   # 任意。1 日に呼んでよい回数（既定 100）
```

API に送るのは、問いの文と、候補の項目の名前。記録の中身は送らない。anlage の画面には認証が無いので、オンにした Anlage に
届く人は、だれでも、1 日の上限まで API を呼べる。どちらの会社に文が送られるかは `ANLAGE_LLM` で決まる: OpenAI を使うときは
`ANLAGE_LLM=openai` と `OPENAI_API_KEY`（`ANTHROPIC_API_KEY` の代わり）。`ANLAGE_LLM=local`（Ollama）と `ANLAGE_LLM=lmstudio`（LM Studio）は、同じ機械の中のサーバーを使い、
外には何も送らない。詳しくは [`docs/nl-query.ja.md`](docs/nl-query.ja.md)。

#### API を Postman で試す

[`docs/demo/postman/`](docs/demo/postman/) に、Postman のコレクション（v2.1）と環境の雛形がある。
FHIR（CapabilityStatement、StructureDefinition、Observation の検索と 1 件、Condition の検索）と openEHR REST（患者 ID から EHR を引く、EHR の取得、AQL の実行、記録の取得）の 9 件。

1. Postman で `anlage.postman_collection.json` と `anlage.postman_environment.json` を取り込み、環境「Anlage（ローカルの Docker）」を選ぶ
2. 環境の `password` に起動時の `ANLAGE_BASIC_AUTH_PASSWORD` を入れる。パスワードは雛形に書き込んで commit しない
3. 「患者 ID から EHR を引く」を送ると、環境の `subject_id`（既定は DEMO-01）の EHR ID が `ehr_id` に入る
4. 「AQL の実行」を送ると、応答の 1 行目の記録の uid が `composition_uid` に入る。そのあと「記録の取得」を送る

5. FHIR の「Observation の検索」と「Condition の検索」は、`ehr_id` の患者の記録を引く（先に 3 を送る）。検索の 1 件目の id が `observation_id` に入る。そのあと「Observation の 1 件」を送る

認証はコレクションの Basic 認証 1 か所で、各要求はそれを引き継ぐ。FHIR の facade が記録に無い値を置くところ（Condition の clinicalStatus など）は[既知の制限](docs/known-limitations.md) 24。

#### 時刻帯

記録の時刻（イベントの時刻と、記録の開始時刻）は、配備先の時刻帯のオフセットつきで書く。患者の画面の日付も、同じ時刻帯で出す。
時刻帯は、環境変数 `ANLAGE_TIME_ZONE`（Rails の時刻帯の名前。`UTC`、`Europe/Berlin` など。既定は `Asia/Tokyo`）で決める
（例: `-e ANLAGE_TIME_ZONE=UTC`）。動いている時刻帯は、患者の画面の「日付の時刻帯」に出る。
すでに保存した記録は、書いたときのオフセットのまま残る（[既知の制限](docs/known-limitations.md) 25）。
`docker run --env-file` に渡す環境変数の例は [`config/env.example`](config/env.example)。

#### 任意の Basic 認証

Anlage には利用者の登録とログインが無い。環境変数で利用者名とパスワードを**両方**与えたときだけ、
全画面と API（AQL 照会、FHIR、openEHR REST）に Basic 認証をかける（`/up` はかけない）。
片方だけを与えると起動しない。Basic 認証は平文で送られるので、TLS の上で使う。
これは最低限の守りで、実在の患者のデータを入れてよいことにはならない
（[`docs/design/basic-auth-plan.md`](docs/design/basic-auth-plan.md)）。

与えずに起動したとき（`ANLAGE_BASIC_AUTH_*` を外した `docker run`）:

- openehr-rails の engine（AQL 照会の画面、`/openehr/fhir`、`/openehr/v1` の openEHR REST）は、production では
  認証の設定が無いと 403 を返す（gem の既定）。与えたときは、入口で認証済みとして engine を開ける（`config/initializers/openehr.rb`）
- **anlage の画面（患者、帳票、カルテ記録、パスカード検索、クエリビルダー、FHIR プロファイル）は、認証なしで開いたままになる**。
  誰でも全患者の記録を見て、作り、修正し、削除できる（[既知の制限](docs/known-limitations.md) 6b）

**ID 基盤でのログイン（OpenID Connect）**は、`ANLAGE_OIDC_ISSUER`・`ANLAGE_OIDC_CLIENT_ID`・`ANLAGE_OIDC_CLIENT_SECRET`・
`ANLAGE_OIDC_REDIRECT_URI` を**すべて**与えたときだけ使う（一部だけを与えたとき、Basic 認証と両方を与えたときは、起動しない）。
Anlage はパスワードを持たない。ログイン、二要素認証、パスワードの再発行は ID 基盤が受け持つ。
ID 基盤には、戻り先として `https://<ホスト>/auth/openid_connect/callback` を登録し、同じ値を `ANLAGE_OIDC_REDIRECT_URI` に与える。
はじめてログインした人は役割なしで、何も見えない。管理者が「職員」の画面で、役割（閲覧、記録、管理）を付ける。
最初の管理者は、利用者番号（`sub`）を `ANLAGE_OIDC_ADMIN_SUBJECTS`（カンマ区切り）で名指しする。
操作が無いまま `ANLAGE_SESSION_TIMEOUT_MINUTES`（既定は 30）分が過ぎると、ログインし直す。
API（`/openehr/v1`、FHIR）は、ログイン済みのブラウザのセッションだけを通す。トークンでの認証は、まだ無い。
ログインして保存した記録には、職員が作成者と、版ごとの変更者（氏名と職員 ID）として残り、記録の画面の版の履歴に氏名が出る
（[`docs/design/oidc-login-plan.md`](docs/design/oidc-login-plan.md)）。

## Current focus

（2026-11-29 更新。v0.3.0 のリリースの PR）

- **v0.3.0**: 患者の画面（プロブレムリスト・経過・検査結果・依頼と紹介状）、画面の定義（定義の組。検査・登録・試しの表示・`/definitions`）、
  クエリビルダーの並べ替えと「文で問う」（既定はオフ）、記録の FHIR の読み出し（Observation・Condition）。変更の一覧は [`CHANGELOG.md`](CHANGELOG.md)
- 受け入れ: 台本 [`docs/demo/acceptance-v0.3.0.md`](docs/demo/acceptance-v0.3.0.md)。まっさらな Docker で通した記録は
  [`docs/reports/acceptance-v0.3.0-log.md`](docs/reports/acceptance-v0.3.0-log.md)
- 依存: openehr 2.9.0／openehr-rails 0.15.0、Ruby 4.0.10
- できないこと: [`docs/known-limitations.md`](docs/known-limitations.md)（**認証と認可が無い**。実在の患者のデータを入れない）
- **次**: openehr 2.10.0 以降と openehr-rails の次の版への版上げのあと、記録の時刻を配備先の時刻帯で書く
  （[`docs/design/record-time-zone-plan.md`](docs/design/record-time-zone-plan.md)）。2 つめの定義の組、ロジックの定義の有効化

## 進行の追い方

- **Issues**: 着手前・発覚時にGitHub Issueを立てる運用（実装目標=goal、
  課題=problem）。テンプレートは[`.github/ISSUE_TEMPLATE/`](.github/ISSUE_TEMPLATE/)
- **[`docs/demo/opt-catalog.md`](docs/demo/opt-catalog.md)**: デモ・テストで
  使うOPT fixtureの一覧（出所・チェックサム・状態）
- **[`docs/upstream-candidates.md`](docs/upstream-candidates.md)**: Anlageで
  発見した知見をgem側（openehr-ruby/openehr-rails）へ還流する観察ログ。
  実際の還流実績: `openehr-rails 0.4.1`、`openehr 2.3.1`/`2.3.2`/`2.4.0`/`2.4.1`
- **[`docs/reports/`](docs/reports/)**: 各フェーズ・Issueの進行ログ（実測記録）
- **[`docs/evidence/`](docs/evidence/)**: 動作確認のスクリーンショット等の証跡

## ライセンス・コミュニティ

NPO法人 openEHR Japan が定期的にオンライン例会を開催している
（[connpass](https://openehr-japan.connpass.com/)）。

外部からのIssue・貢献の受け入れは準備中（Issueテンプレートは整備済み。
正式受付は追って告知）。
