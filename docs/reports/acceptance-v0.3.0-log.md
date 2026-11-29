# 受け入れの台本（v0.3.0）の実行の記録

裁定 ID: R-20261129-1（3）。Issue: #305。台本: `docs/demo/acceptance-v0.3.0.md`。

## R1（2026-11-29）まっさらな Docker で台本を通した

- 基準点: anlage main `a8ea3df`（openehr-rails 0.15.0 の版上げ #290 のあと）。この main から `docker build -t anlage:v030-acc .`（A1。最後の行は `naming to docker.io/library/anlage:v030-acc done`）
- 環境: 開発機（WSL2）の Docker 29.9.1。volume は新しく作った（`anlage-acc-storage`）。開発機の 8080 は別のコンテナが使っていたので、`-p 8081:80` で動かした（台本の A2 に、替え方を書いた）
- 実行: A1〜B2、L1〜L4・L9 は shell のコマンド。画面の行は headless Chrome（Capybara・Selenium）で、台本と同じ操作列を流した。I 節は、Postman のコレクションと同じ要求（URL・本文）を HTTP で送った
  - 実行の道具（ruby のスクリプト）は scratch に置いた。リポジトリには入れない（台本は人間が画面で通すもので、道具はこの記録のためのもの）
  - 道具の誤りで、途中まで 4 回やり直した（下の「道具の誤り」）。最後は、`demo:reset` のあとに A5〜L8 を一続きで流した（下の表）。製品の側の不具合は見つからなかった
- **結果: 台本の行は、下の「確かめていないこと」を除いて、すべて台本どおり**（台本の誤り 1 か所は直した: I10）

| # | 結果 | 出たもの |
|---|---|---|
| A3 | PASS | 起動から約 8 秒で 200 |
| A4 | PASS | 401 |
| A5 | PASS | h1=テンプレートの取り込み、警告あり |
| A6 | PASS | 6 画面とも警告あり。AQL 照会の見出しは AQL Query Console |
| A7 | PASS | h1=定義の組、注記、「登録した定義の組はありません。」。ナビは 6 項目（定義の組は無い） |
| B1 | PASS | 「demo:reset は production では実行しない（…ANLAGE_ALLOW_DEMO_RESET=1 を与える）」 |
| B2 | PASS | `templates=5 compositions=79 rm_compositions=84` |
| B3 | PASS | CardiologyEncounter／LabResultReport／ProblemList／bmi_calculation／COLNEC Patient Blood Pressure.v0 |
| B4 | PASS | 9 行、DEMO-01〜09、anlage |
| J1 | PASS | 2型糖尿病 確定 2018-04-01 2026-01-15／糖尿病性腎症 確定 2025-10-01／高血圧症 確定 2020-06-01。部品の並びは problem_list・time_series・lab_table・records |
| J2 | PASS | 収縮期 148・152・138・134、拡張期 86・92・84・82 |
| J3 | PASS | 空腹時血糖 156・142・128、HbA1c 8.1・7.6・7.2、クレアチニン 1.32・（空欄）・1.45 |
| J4 | PASS（一部） | 「グラフ」を押せた。折れ線の点の数は数えていない |
| J5 | PASS | 記録の中身 血圧 収縮期 134.0 mm[Hg] 拡張期 82.0 mm[Hg]（別の回。`demo:reset` のあと） |
| J6 | PASS | 部品は「検査結果」「カルテ記録」だけ。2026-06-15: 白血球数 48500・芽球 58・ヘモグロビン 8.9・血小板数 2.1・LDH 1150 |
| J9 | PASS | AQL Query Console。問いは `…FROM EHR e[ehr_id/value=$ehr_id] CONTAINS COMPOSITION c`、パラメータ `{"ehr_id":"<DEMO-07 の EHR ID>"}`、結果の表は 0 行（実行していない）（別の回） |
| C1 | PASS | 注記あり、保存のボタン無し |
| C2 | PASS | h1=患者: DEMO-01、18 件、先頭 CardiologyEncounter — 記録日 2026-10-15、jp_referral — 記録日 2026-08-03。閲覧の画面の注記「この記録のテンプレートは登録されていません。閲覧だけです。」（別の回） |
| C3 | PASS | いまの患者: DEMO-01 |
| D1 | PASS | h2=テンプレートの取り込み: jp_referral、登録版 v1.0.0／テンプレート版 0.2.0 |
| D2 | PASS | 登録した |
| D3 | PASS | 注記なし、保存のボタンあり |
| D4 | PASS | flash=保存しました、h1=カルテ記録: jp_referral |
| D5 | PASS | 19 件、先頭 jp_referral — 記録日 2026-11-29 |
| J7 | PASS | プロブレムリスト（白血病 疑い 2026-06-01 2026-06-18。列の見出し「プロブレム・診断の名称」）、依頼と紹介状（2026-06-18 jp_referral） |
| E1 | PASS | 6 行（X病院 2型糖尿病 2026-08-03T00:00:00Z、Y病院 慢性腎臓病 2026-11-29T00:20:28Z、X病院 狭心症・白血病・悪性リンパ腫・多発性骨髄腫） |
| E2 | PASS | 1 行（Y病院 慢性腎臓病） |
| F1 | PASS | 2 行 148.0・152.0 |
| K1 | PASS | 2 行 152.0・148.0。`ORDER BY o/data[at0001]/events[at0006]/data[at0003]/items[at0004]/value/magnitude DESC` |
| F2 | PASS | 9 行 |
| F3 | PASS | 11 行、`OR NOT EXISTS` あり |
| F4 | PASS | 6 行（v1 162・158・146・142、v2 148・152） |
| F5 | PASS | 7 行（ProblemList 3、jp_referral 4） |
| K2 | PASS | 19 行。先頭 花粉症 2015-03-01T00:00:00Z、2型糖尿病 2016-01-01T00:00:00Z、2型糖尿病 2018-04-01T00:00:00Z。最後は 多発性骨髄腫（発症日時なし）。`ORDER BY ev/data[at0001]/items[at0077]/value ASC` |
| K3 | PASS | 「文で問う（LLM）は、オフです。…」 |
| G1 | PASS | 先頭 Body mass index、別名「BMI」で一致 |
| G2 | PASS | CardiologyEncounter あり、patient_blood_pressure なし（別の回） |
| H1 | PASS | 記録の中身 収縮期 134.0 mm[Hg] 拡張期 82.0 mm[Hg]、修正の帳票の収縮期 134.0 |
| H2 | PASS | flash=修正しました、版 1・版 2（この版）。記録の中身の収縮期 133.0 mm[Hg]（別の回） |
| H3 | PASS | flash=削除しました、`/compositions` |
| H4 | PASS | 18 件 |
| H5 | PASS | 148・152・138。「EHR ID を写す」で「写しました」（別の回） |
| I1・I4 | PASS | 200、`openehr-problemlist-evaluation-problem-diagnosis-v1`（I1 はリンクの先と同じ URL を HTTP で開いた） |
| I3 | PASS | 200 CapabilityStatement |
| I4a | PASS | 200、DEMO-01 の EHR ID |
| I5 | PASS | 200 EHR DEMO-01 |
| I6 | PASS | 200、3 行 148.0・152.0・138.0 |
| I7 | PASS | 200 COMPOSITION、template_id CardiologyEncounter、context の start_time `2026-01-15T00:00:00Z`、setting 238 other care、category 433 event |
| I8 | PASS | 200 Bundle、total 25、1 件目 blood_pressure.v2、`2026-01-15T00:00:00Z`、148.0 |
| I9 | PASS | 200 Observation、id が同じ |
| I10 | PASS（台本を直した） | 200、total 5（at0076 が 3、verificationStatus なしが 2〔2型糖尿病、慢性腎臓病〕）、clinicalStatus はすべて unknown |
| L1 | PASS | エラー 0 件、案 1 件（D8）。終了コード 0 |
| L2 | PASS | flowchart LR、3 節・3 辺 |
| L3 | PASS | 527 行。節は「テンプレート」「部品」「検査」「スキーマ」「例」。UUID の形の文字と DEMO- は 0 件 |
| L4 | PASS | 「組 clinic_example の版 0.1.0 を下書きで登録した（id 2）。案 1 件」、list は 0.1.0 draft |
| L5 | PASS | clinic_example・0.1.0・下書き・rake（unknown）・通る（案 1 件） |
| L6 | PASS | h1=定義の組 clinic_example 0.1.0、通る（案 1 件）と D8、遷移の図（svg 1）、前の版はありません。C3 で患者を選んでいたので、試しの表示のリンクが出た |
| L7 | PASS | `?preview=2`、上の文「下書き clinic_example 0.1.0 を試しに表示しています。ここから開いた帳票で保存すると、本当に保存されます。」、部品 problems・labs・blood_pressure・other_records・actions |
| L8 | PASS | lab_entry の画面 → 保存 → flash=保存しました、`?preview=2&screen=patient_chart`、上の文も同じ、「受け入れの試し（mmol/L）」の行 |
| L9 | PASS | 「組 clinic_example の版 0.1.0 を動かした」、list は 0.1.0 active |
| L10 | PASS | 起動し直したあと、`?preview` なしで clinic_example 0.1.0 patient_chart、部品は L7 と同じ、上の文なし。`/definitions` の状態は「動いている」 |
| L11 | PASS | builtin 1.0.0 patient_chart と「定義の組 no_such_bundle に、動いている版がありません。既定の画面を出しています。」 |

「別の回」は、最後の一続きの回では取りそこねた行（下の「道具の誤り」）を、`demo:reset` のあとに取り直したもの。

## 確かめていないこと

- Postman の画面そのもの（I2 の取り込み、Test Results、環境の変数が入ること）。要求は、コレクションの JSON から同じ URL・本文で送った。I2 のフォルダの件数（FHIR 5・openEHR REST 4）は、コレクションの JSON から数えた
- J4 の折れ線の点の数
- 実際のブラウザでの Basic 認証の入力（道具は、資格情報つきの URL で 1 度開いてから、資格情報の無い URL で操作した）

## 台本を直したところ（v0.2.0 の台本の側の誤り）

- I10: v0.2.0 の台本は `total` を 3 としていた。通す順（D2 で jp_referral を登録し、D4 で紹介状を保存したあと）では、DEMO-01 の紹介状 2 件の傷病名も Condition に出て、5 になる。facade は、動いているテンプレートの記録を読む（既知の制限 19 の解消のあと）。製品の挙動として正しい

## v0.2.0 の台本からの差（製品の変化）

- I7: openehr-rails 0.15.0 から、REST の記録に context（start_time、setting）と category が付く
- J 節: v0.2.1 の分（患者の画面）と、J9（「この患者の記録を AQL で引く」）
- K 節（並べ替え、日時の並べ替え、文で問うの既定のオフ）、L 節（定義の組）、A7（`/definitions`）は新しい
- 帳票からの記録（D4）と初期データで、患者の画面・AQL・FHIR の日時の文字は v0.2.0 と同じ（`…T00:00:00Z`）。openehr-rails 0.15.0 の、日まで・月までのイベントの時刻の表示の変化（既知の制限 23）は、初期データには当たらない

## 道具の誤り（製品の側ではない）

1. 資格情報を URL に入れたまま画面を開いたので、画面の中の `fetch`（AQL 照会、テンプレートの取り込み）が Chrome に断られた（`Request cannot be constructed from a URL that includes credentials`）。資格情報つきの URL で 1 度開いてから、資格情報の無い URL で操作するように直した。人がブラウザの入力欄で入れるときは当たらない
2. 選択子の誤り（AQL 照会の URL は `/openehr/query`、パスカードは `article.pathcard`、FHIR の metadata は `/openehr/fhir/metadata` など）
3. 押したあと、画面の読み直しを待たずに読んだ（クエリビルダーの件数、見出し）。待つように直した
4. 2 回目の流しで、D 節が失敗したまま H 節が走り、記録の状態がずれた。そのたびに `demo:reset` から流し直した
