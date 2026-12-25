# 病名登録と 1 号用紙の中段（傷病名欄）

`skoba/anlage#365`。小林の指示（2026-12-25）による。関連: `docs/design/terminology-service-plan.md`（標準病名の検索。ここでは扱わない）。

## 1. 形

- 病名登録の画面は、病名 1 つ = COMPOSITION 1 つのテンプレートから、実行時に作る帳票（`forms#show`）。病名登録に専用の入力画面は書かない
- 1 号用紙の画面（`GET /patients/:id/form1`）は、患者の記録を引いて、様式第一号(一)の 1 の中段の列に並べる。読むだけで、保存しない
- 一覧を 1 つの COMPOSITION として保存する形は、この計画に含めない

## 2. どの記録を行にするか

`EVALUATION.problem_diagnosis.v1` 1 つが 1 行。次のどちらかに当たるものだけ:

- 中に `CLUSTER.problem_diagnosis_outcome.v0` がある
- 記録のテンプレートが、その CLUSTER を持つ（診療開始日も転帰も書かずに保存すると、CLUSTER は記録に残らない。黙って消さない）

ProblemList や紹介状の傷病名は、臨床の記録なので出さない。

## 3. 列

| 列 | 出どころ |
|---|---|
| 傷病名 | problem_diagnosis の at0002。診断確度（at0073）が「疑い」（at0074）なら「（疑い）」を付ける |
| 職務 | 適用保険の CLUSTER（`applicable_coverage.v0`）の at0009。at0022 は「上」、at0023 は「外」 |
| 開始 | 転帰の CLUSTER の at0005（診療開始日） |
| 終了 | at0006（診療終了日） |
| 転帰 | at0001。at0008 は「治ゆ」、at0014 は「死亡」、at0015 は「中止」。ほかの値は、読み替えずに記録の文字のまま |
| 期間満了予定日 | 空欄（船員保険の記録に置く予定の項目） |
| 適用保険（様式の中段には無い欄） | 適用保険の CLUSTER の区分 at0002 と、「適用する保険・公費」at0003 の名称 at0005。CLUSTER が無ければ空欄 |

- 発症日時（at0077）や治癒日時（at0030）は、病気の時間なので、開始・終了に使わない。無ければ空欄
- 並びは開始の古い順。開始の無い行は最後
- at-code は `config/chart_defaults.yml` に置く。openehr-templates-jp `e2d226c` の `openEHR-EHR-CLUSTER.problem_diagnosis_outcome.v0.adl` と、CKM の problem_diagnosis.v1 で確かめた

適用保険の at0003 は、CLUSTER アーキタイプの中の、アーキタイプの根でない CLUSTER。帳票の組み立て・読み戻し・並びを、この形に対応させた
（`web_template` の field の `inner_clusters`）。前に登録したテンプレートは、`rake templates:rebuild_web_template` で効く。

## 4. 行き来

- 「病名を登録」は、その患者を選んでから帳票へ進む（POST）。別の患者を選んだままで、違う EHR に保存されるのを防ぐ
- 帳票は `next=form1` の印を持ち、保存・修正のあと、保存した記録の患者の 1 号用紙に戻る。印は決まった値だけを受ける（URL は受けない）

## 5. 試験

一覧の spec は、実在のアーキタイプ ID と at-code で書いた合成の canonical を RM に commit して確かめる（様式に無い転帰など、OPT の外の値も見るため）。
登録・修正と 1 号用紙の通しは、人間が作った `spec/fixtures/opt/jp_problem_list.opt`（openehr-templates-jp `6122a6c`、2026-12-26）で確かめる。

この OPT はプロブレム・診断が 0..* の一覧の形。帳票は繰り返しを 1 件ぶんだけ組むので、保存は病名 1 つ = COMPOSITION 1 つになる。1 つの COMPOSITION に病名が 2 つ以上ある記録は、1 号用紙には出るが、帳票からは修正できない。
