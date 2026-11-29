# 受け入れの台本（v0.3.0）

裁定 ID: R-20261129-1（3）。Issue: #305。この台本を、まっさらな Docker で最後まで通す。
各行は「操作」と「画面に出るはずの結果」の対。結果が違ったら、行の番号と、出た結果を書き留める。

- 値は合成で、患者は架空（`docs/design/sample-data-plan.md`）。実在の患者のデータを入れない
- 文言は `docs/demo/ui-vocabulary.md` の写し
- 下の `<pw>` は、自分で決めた長いパスワードに置き換える
- 実行の記録: `docs/reports/acceptance-v0.3.0-log.md`
- 土台は v0.2.0 の台本（`docs/demo/acceptance-v0.2.0.md`）。行の番号は v0.2.0 と同じものを使う。v0.3.0 で足した行は、A7、J9、K 節、L 節と、I7 の書き足し。
  v0.2.0 の台本と結果が違う行は、その行に書いた

**通す順**: A → B → J1〜J6・J9 → C → D → J7 → E → F → K → G → H → I → L。
J の件数は、B2 の初期データのすぐあと（D 節で紹介状を足す前）のもの。L は最後（L で記録を 1 件足し、コンテナを起動し直す）。

## A. Docker での起動

| # | 操作 | 画面に出るはずの結果 |
|---|---|---|
| A1 | リポジトリの根で `docker build -t anlage .` | 最後に `naming to docker.io/library/anlage` が出て、終わる |
| A2 | `docker volume rm anlage-storage`（前の volume があれば。無ければ「no such volume」で構わない）のあと、`docker run -d --name anlage -p 8080:80 -e SECRET_KEY_BASE=$(openssl rand -hex 64) -e ANLAGE_BASIC_AUTH_USERNAME=demo -e ANLAGE_BASIC_AUTH_PASSWORD=<pw> -v anlage-storage:/rails/storage anlage` | コンテナの ID が 1 行出る（8080 がほかで使われていれば、`-p 8081:80` などに替え、下の URL も替える） |
| A3 | `curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8080/up` を、`200` が出るまで数秒おきにくり返す | 起動の直後は `000`（まだつながらない）、途中は `502`（前に立つ proxy が先に起きる）。起動すると `200`（`/up` に Basic 認証はかからない） |
| A4 | `curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8080/patients` | `401` |
| A5 | ブラウザで http://localhost:8080/ を開き、利用者名 `demo` とパスワード `<pw>` を入れる | 見出し「テンプレートの取り込み」（テンプレートの画面）。左のナビの先頭に、地の色を変えて「参照実装です。認証がありません。実在の患者のデータを入れないでください。外から届く場所で動かさないでください。」 |
| A6 | 左のナビを上から順に押す（患者／テンプレート／カルテ記録一覧／パスカード検索／クエリビルダー／AQL 照会） | どの画面にも A5 の警告が出る。AQL 照会も開ける（403 にならない） |
| A7 | アドレス欄に http://localhost:8080/definitions（v0.3.0 から。ナビには無い） | 見出し「定義の組」、注記「この画面は読むだけです。登録・動かす・戻すは、サーバで rake definitions:register・definitions:activate・definitions:restore を実行します。」、「登録した定義の組はありません。」 |

## B. 初期データの投入

| # | 操作 | 画面に出るはずの結果 |
|---|---|---|
| B1 | `docker exec anlage bin/rails demo:reset` | 「demo:reset は production では実行しない（全データを消して入れ直す。実行するなら ANLAGE_ALLOW_DEMO_RESET=1 を与える）」で止まる |
| B2 | `docker exec -e ANLAGE_ALLOW_DEMO_RESET=1 anlage bin/rails demo:reset` | 最後の行が `templates=5 compositions=79 rm_compositions=84` |
| B3 | ナビ「テンプレート」 | カードが 5 枚（CardiologyEncounter、LabResultReport、ProblemList、bmi_calculation、COLNEC Patient Blood Pressure.v0〔patient_blood_pressure.v1〕） |
| B4 | ナビ「患者」 | 表に 9 行（DEMO-01〜DEMO-09。名前空間は anlage） |

## J. 患者の画面（B2 のすぐあとに通す）

| # | 操作 | 画面に出るはずの結果 |
|---|---|---|
| J1 | ナビ「患者」→ DEMO-01 | 見出しの下に「プロブレムリスト」（列「プロブレム・診断名・診断確度・発症日時・記録日」）が 3 行: 2型糖尿病（2018-04-01）・糖尿病性腎症（2025-10-01）・高血圧症（2020-06-01）、確度はいずれも「確定」、記録日 2026-01-15。その下に「経過」「検査結果」「カルテ記録」 |
| J2 | 同じ画面の「経過」 | 「収縮期（CardiologyEncounter、mm[Hg]）」の折れ線と表（2026-01-15 148・04-15 152・07-15 138・10-15 134。整数の値に小数点を付けない）。拡張期（86・92・84・82）、身長・体重・Body mass index も同じ形 |
| J3 | 同じ画面の「検査結果」 | 表の列は「項目」と 2026-01-15・2026-04-15・2026-07-15。行は「空腹時血糖（mg/dL）」156・142・128、「HbA1c（%）」8.1・7.6・7.2、「クレアチニン（mg/dL）」1.32・（空欄）・1.45 |
| J4 | 「HbA1c（%）」の行の「グラフ」 | 表の下に「HbA1c（%）」の折れ線（点が 3 つ） |
| J5 | 「経過」の収縮期の表の「2026-10-15」 | 記録の画面。「記録の中身」に「収縮期 134.0 mm[Hg]」 |
| J6 | ナビ「患者」→ DEMO-07 | 「プロブレムリスト」と「経過」は出ない。「検査結果」は列 2026-06-15 の 5 行（白血球数 48500・芽球（末梢血）58・ヘモグロビン 8.9・血小板数 2.1・LDH 1150）、各 1 つの値で「グラフ」は無い |
| J9 | 同じ画面の「この患者の記録を AQL で引く」 | AQL 照会が開く。問いの欄に `FROM EHR e[ehr_id/value=$ehr_id] CONTAINS COMPOSITION c` の問い、パラメータの欄に `{"ehr_id":"<DEMO-07 の EHR ID>"}`。開いただけでは実行しない（結果の表は出ない） |

## C. 患者を選ぶ

| # | 操作 | 画面に出るはずの結果 |
|---|---|---|
| C1 | ナビ「テンプレート」→ ProblemList の「帳票に入力」 | 注記「患者を選んでいません。保存するには、先に患者を選んでください。」。保存のボタンが無い |
| C2 | ナビ「患者」→ DEMO-01 | 見出し「患者: DEMO-01」。「カルテ記録」に 18 件、記録日の新しい順。先頭は「CardiologyEncounter — 記録日 2026-10-15」。紹介状のサンプル「jp_referral — 記録日 2026-08-03」も出る（テンプレート未登録。押すと閲覧の画面で、注記「この記録のテンプレートは登録されていません。閲覧だけです。」と項目の一覧） |
| C3 | 「この患者を選ぶ」 | ナビの下に「いまの患者: DEMO-01」と「選択を外す」 |

## D. 紹介状を帳票から入力して保存

| # | 操作 | 画面に出るはずの結果 |
|---|---|---|
| D1 | ナビ「テンプレート」→「ファイルを選択」→ `spec/fixtures/opt/jp_referral.opt` | 見出し「テンプレートの取り込み: jp_referral」、「アーキタイプ検出」の記録、「登録版 v1.0.0／テンプレート版 0.2.0」、ボタン「登録」 |
| D2 | 「登録」 | カードが 6 枚になり、jp_referral のカードに「登録版 v1.0.0／テンプレート版 0.2.0」 |
| D3 | jp_referral の「帳票に入力」 | 帳票。患者の注記は出ず、ボタン「保存」がある |
| D4 | 「サービス依頼」のサービス名に「精査」、「紹介元医療機関」の名称に「A診療所」、「紹介先医療機関」の名称に「Y病院」、「傷病名」の名称に「慢性腎臓病」を入れて「保存」 | flash「保存しました」、見出し「カルテ記録: jp_referral」 |
| D5 | ナビ「患者」→ DEMO-01 | 「カルテ記録」が 19 件。先頭が「jp_referral — 記録日 <今日>」 |
| J7 | ナビ「患者」→ DEMO-07（D2 で jp_referral を登録したあと） | 「依頼と紹介状」に 1 行（2026-06-18、jp_referral）。「プロブレムリスト」に 1 行（白血病、疑い、発症日時 2026-06-01）。この表の列の見出しは「プロブレム・診断の名称」（jp_referral の項目の名前） |

## E. 紹介先と紹介日で引く（AQL 照会）

| # | 操作 | 画面に出るはずの結果 |
|---|---|---|
| E1 | ナビ「AQL 照会」（見出しは engine の英語の「AQL Query Console」）の入力欄に、下の AQL（紹介先・傷病名・紹介日）を貼り、「Run query」 | 6 行: `X病院・2型糖尿病・2026-08-03T00:00:00Z`、`Y病院・慢性腎臓病・<D4 で保存した時刻>`、`X病院・狭心症・2026-05-12T00:00:00Z`、`X病院・白血病・2026-06-18T00:00:00Z`、`X病院・悪性リンパ腫・2026-07-09T00:00:00Z`、`X病院・多発性骨髄腫・2026-08-20T00:00:00Z` |
| E2 | 入力欄の AQL の末尾に `WHERE c/context/start_time/value >= "2026-09-01T00:00:00Z"` を足して「Run query」 | 1 行: `Y病院・慢性腎臓病・<D4 で保存した時刻>`（紹介日で絞れる） |

E1 の AQL:

```
SELECT i/protocol[at0008]/items[openEHR-EHR-CLUSTER.organisation.v1, '紹介先医療機関']/items[at0001]/value/value AS receiver,
       ev/data[at0001]/items[at0002]/value/value AS diagnosis,
       c/context/start_time/value AS referred_at
FROM EHR e CONTAINS COMPOSITION c[openEHR-EHR-COMPOSITION.request.v1]
     CONTAINS (INSTRUCTION i[openEHR-EHR-INSTRUCTION.service_request.v1]
               AND EVALUATION ev[openEHR-EHR-EVALUATION.problem_diagnosis.v1])
```

## F. クエリビルダー

| # | 操作 | 画面に出るはずの結果 |
|---|---|---|
| F1 | ナビ「クエリビルダー」→「探したい項目」に「収縮期」→「検索」→ CardiologyEncounter の「収縮期」で「表示する項目に足す」と「条件に足す」→ 演算子「>=」、値「140」→「実行」 | 「2 行」。148.0 と 152.0 |
| F2 | ナビ「クエリビルダー」→「診断名」で検索 → ProblemList の「プロブレム・診断名」を「表示する項目に足す」→「診断確度」で検索 → 「条件に足す」→「確定」にチェック →「実行」 | 「9 行」 |
| F3 | F2 の条件の「未記入を含む」にチェック →「実行」 | 「11 行」（確定 9 と、確度を書かない紹介状 2: 2型糖尿病（DEMO-01）、慢性腎臓病（D4）。DEMO-05 の紹介状の狭心症は「疑い」なので入らない）。AQL に `OR NOT EXISTS` が出る |
| F4 | ナビ「クエリビルダー」→ F1 と同じ選択と条件で、「版をまたいで引く」にチェック →「実行」 | 先頭の列「アーキタイプの版」つきで「6 行」（v1 の 162・158・146・142、v2 の 148・152） |
| F5 | ナビ「クエリビルダー」→ F2 と同じ選択で、条件は「疑い」にチェック、「テンプレートも表示する」にチェック →「実行」 | 「7 行」。先頭の列の見出しが「テンプレート」で、ProblemList が 3 行、jp_referral が 4 行 |

## K. 並べ替えと、文で問う（v0.3.0 から）

| # | 操作 | 画面に出るはずの結果 |
|---|---|---|
| K1 | F1 の画面（実行のあと）で「並べ替え」に「収縮期」、向きに「降順」を選んで「実行」（skoba/anlage#242） | 「2 行」。152.0、148.0 の順。AQL の末尾に `ORDER BY o/data[at0001]/events[at0006]/data[at0003]/items[at0004]/value/magnitude DESC` |
| K2 | ナビ「クエリビルダー」→「診断名」で検索 → ProblemList の「プロブレム・診断名」を「表示する項目に足す」→「発症日時」で検索 → ProblemList の「発症日時」を「表示する項目に足す」→「並べ替え」に「発症日時」、向き「昇順」→「実行」（日時の項目の並べ替え。openehr 2.9.0 から） | 「19 行」。先頭は 花粉症・2015-03-01T00:00:00Z、2型糖尿病・2016-01-01T00:00:00Z、2型糖尿病・2018-04-01T00:00:00Z。発症日時の無い行（多発性骨髄腫など）は最後。AQL の末尾に `ORDER BY ev/data[at0001]/items[at0077]/value ASC` |
| K3 | ナビ「クエリビルダー」の先頭の「文で問う」 | 「文で問う（LLM）は、オフです。オンにする方法は docs/nl-query.md にあります（環境変数 ANLAGE_LLM を設定して、起動し直します）。」（既定はオフ。オンにするのは運用する人。外の API を呼ぶアダプタは、鍵とモデルを与えたときだけ） |

## G. パスカード検索（別名を含む）

| # | 操作 | 画面に出るはずの結果 |
|---|---|---|
| G1 | ナビ「パスカード検索」→「BMI」で検索 | 先頭のカードが「Body mass index」で、「別名「BMI」で一致」 |
| G2 | 「収縮期」で検索 | CardiologyEncounter の「収縮期」のカードが出る。patient_blood_pressure.v1 の収縮期は出ない（この OPT の名前は英語の「Systolic」。既知の制限 5a） |

## H. カルテ記録の修正と削除

| # | 操作 | 画面に出るはずの結果 |
|---|---|---|
| H1 | ナビ「患者」→ DEMO-01 → カルテ記録の「CardiologyEncounter — 記録日 2026-10-15」を開く →「修正」 | 開いた記録の画面に見出し「記録の中身」、入れ子の見出し「血圧」の下に「収縮期 134.0 mm[Hg]」と「拡張期 82.0 mm[Hg]」。「修正」で修正の帳票。同じ値（収縮期 134.0）が入っている |
| H2 | 収縮期を 133 にして「保存」 | flash「修正しました」。「版の履歴」に 2 行（版 1、版 2（この版））。「記録の中身」の収縮期は 133.0 mm[Hg] |
| H3 | 同じ記録の画面で「削除」→ 確認「このカルテ記録を削除しますか？」で OK | flash「削除しました」。カルテ記録一覧に、その記録が無い |
| H4 | DEMO-01 の画面 | 「カルテ記録」が 18 件（H3 の記録が消えた） |
| H5 | 画面の「EHR ID」の横の「EHR ID を写す」を押し（「写しました」が出る）、ナビ「AQL 照会」に下の AQL を貼って、`<EHR ID>` を写した EHR ID に置き換え、「Run query」 | 3 行: 148・152・138（H3 で削除した記録は AQL にも出ない） |

H5 の AQL:

```
SELECT o/data[at0001]/events[at0006]/data[at0003]/items[at0004]/value/magnitude AS systolic
FROM EHR e[ehr_id/value='<EHR ID>'] CONTAINS COMPOSITION c CONTAINS OBSERVATION o[openEHR-EHR-OBSERVATION.blood_pressure.v2]
```

## I. API（Postman）

コレクションと環境の雛形は `docs/demo/postman/`。Postman の画面での見え方を確かめる。

| # | 操作 | 画面に出るはずの結果 |
|---|---|---|
| I1 | ナビ「テンプレート」→ ProblemList の「詳細」→「FHIR プロファイル」のリンク | JSON。`resourceType` が `StructureDefinition`、`id` が `openehr-problemlist-evaluation-problem-diagnosis-v1` |
| I2 | Postman で `docs/demo/postman/anlage.postman_collection.json` と `anlage.postman_environment.json` を取り込み（Import）、環境「Anlage（ローカルの Docker）」を選ぶ。環境の `password` に `<pw>` を入れる（`subject_id` は DEMO-01 のまま） | コレクション「Anlage（参照実装）の API」に、フォルダ「FHIR」（5 件）と「openEHR REST」（4 件） |
| I3 | 「FHIR」→「CapabilityStatement（metadata）」を Send | 200。`resourceType` が `CapabilityStatement` |
| I4 | 「StructureDefinition（ProblemList の問題・診断）」を Send | 200。`id` が `openehr-problemlist-evaluation-problem-diagnosis-v1`（I1 と同じ） |
| I4a | 「openEHR REST」→「患者 ID から EHR を引く」を Send | 200。`ehr_id/value` が DEMO-01 の EHR ID。環境の `ehr_id` に、その EHR ID が入る |
| I5 | 「openEHR REST」→「EHR の取得」を Send | 200。`_type` が `EHR`、`ehr_status/subject/external_ref/id/value` が `DEMO-01` |
| I6 | 「AQL の実行」を Send | 200。`rows` が 3 行（148・152・138。H3 で削除した記録は出ない）。環境の `composition_uid` に 1 行目の uid が入る |
| I7 | 「記録の取得」を Send | 200。`_type` が `COMPOSITION`、`archetype_details/template_id/value` が `CardiologyEncounter`。v0.3.0 から、`context` に `start_time`（`2026-01-15T00:00:00Z`）と `setting`（openehr 238「other care」）があり、`category` は openehr 433「event」（openehr-rails 0.15.0） |
| I8 | 「FHIR」→「Observation の検索（その患者）」を Send（I4a のあと） | 200。`resourceType` が `Bundle`、`total` が 25（初期データの 26 から、H3 で削除した 1 件を除く）。1 件目は `code` が `openEHR-EHR-OBSERVATION.blood_pressure.v2`、`effectiveDateTime` が `2026-01-15T00:00:00Z`、`component` の収縮期が 148.0。環境の `observation_id` に 1 件目の id が入る |
| I9 | 「Observation の 1 件」を Send | 200。`resourceType` が `Observation`、`id` が I8 の 1 件目と同じ |
| I10 | 「Condition の検索（その患者のプロブレムリスト）」を Send | 200。`total` が 5: ProblemList の 3（2型糖尿病・糖尿病性腎症・高血圧症。`verificationStatus` が `at0076`「確定」）と、DEMO-01 の紹介状の傷病名 2（2型糖尿病〔初期データ〕と慢性腎臓病〔D4〕。確度を書いていないので `verificationStatus` は無い）。各件の `clinicalStatus` は `unknown`（facade が置く値。既知の制限 24）。v0.2.0 の台本の「3」は、D 節で登録した jp_referral の記録を数えていなかった |

## L. 定義の組（v0.3.0 から。skoba/anlage#257〜#296）

例の組 `docs/definitions/example/`（clinic_example）を、検査 → 図 → 材料 → 登録 → 画面 → 試しの表示 → 動かす、の順に通す。
定義の組の書き込みは rake だけ（認証が無いあいだ。画面は読むだけ）。

| # | 操作 | 画面に出るはずの結果 |
|---|---|---|
| L1 | `docker exec anlage bin/rails definitions:lint DIR=docs/definitions/example` | `定義の組 docs/definitions/example: エラー 0 件、案 1 件` と、`logic/bmi_rules.yml: reviewed_by が無い。案として扱い、保存には効かない  [D8]`。終了コード 0 |
| L2 | `docker exec anlage bin/rails definitions:diagram DIR=docs/definitions/example` | Mermaid の `flowchart LR`。節は「患者の画面」「検査結果の入力」「帳票 LabResultReport」、辺は「検査結果を入力」「保存して患者の画面へ」「保存のあと」 |
| L3 | `docker exec anlage bin/rails definitions:context` | 先頭が `# 定義を書くための材料（rake definitions:context）`。登録済みのテンプレートごとの項目の表（name・見出し・型・単位・archetype_id・at-code） |
| L4 | `docker exec anlage bin/rails definitions:register DIR=docs/definitions/example` のあと `docker exec anlage bin/rails definitions:list` | `組 clinic_example の版 0.1.0 を下書きで登録した（id <n>）。案 1 件`。list は `組 clinic_example` と `0.1.0  draft` |
| L5 | http://localhost:8080/definitions を開き直す | 表に 1 行: clinic_example・0.1.0・下書き・rake（<実行した利用者>）・通る（案 1 件）・<登録した日時> |
| L6 | 「clinic_example」 | 見出し「定義の組 clinic_example 0.1.0」。「いまのテンプレートでの検査」に「通る（案 1 件）」と D8 の案。「遷移の図」に図。「前の版との差分」に「前の版はありません。」。患者を選んでいれば「この版を、患者 DEMO-01 の画面で試しに表示」、選んでいなければ「試しに表示するには、先に患者を選んでください。」 |
| L7 | 「この版を、患者 DEMO-01 の画面で試しに表示」 | 患者の画面（URL に `?preview=<n>`）。上に「下書き clinic_example 0.1.0 を試しに表示しています。ここから開いた帳票で保存すると、本当に保存されます。」。部品は、例の組の並び（プロブレムリスト、検査結果、血圧の時系列、ほかの記録、ボタン「検査結果を入力」） |
| L8 | 「検査結果を入力」→「保存して患者の画面へ」→ 帳票に、検査名「血液検査」、分析名「受け入れの試し」、分析結果「3.5」、単位「mmol/L」を入れて「保存」 | flash「保存しました」。保存のあと、試しの表示のままの患者の画面に戻る（URL に `preview=<n>&screen=patient_chart`、上の文も同じ）。検査結果に「受け入れの試し（mmol/L）」の行。**この記録は本当に保存されている**（L7 の文のとおり） |
| L9 | `docker exec anlage bin/rails definitions:activate BUNDLE=clinic_example VERSION=0.1.0` のあと `definitions:list` | `組 clinic_example の版 0.1.0 を動かした`。list は `0.1.0  active`。`/definitions` の状態は「動いている」 |
| L10 | `docker rm -f anlage` のあと、A2 の `docker run` に `-e ANLAGE_DEFINITION_BUNDLE=clinic_example` を足して起動し直し（volume は同じ）、患者の画面（DEMO-01） | `?preview` なしで、L7 と同じ部品の並び（例の組の動いている版）。上の文は無い |
| L11 | （確かめ）L10 の `ANLAGE_DEFINITION_BUNDLE` を、登録していない名前（例 `no_such_bundle`）にして起動し直し、患者の画面 | 既定の画面（組み込みの定義）と、上に「定義の組 no_such_bundle に、動いている版がありません。既定の画面を出しています。」 |

## 後片付け

`docker rm -f anlage` と `docker volume rm anlage-storage`。
