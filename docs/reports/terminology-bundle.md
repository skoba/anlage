# バンドル報告: 用語サービス 1〜3 段

裁定: R-20261129-10（1〜3 段を進める）。種別: **バンドル報告**（完了申請）。本フェーズのログ: `docs/reports/terminology-log.md`（R1〜R3）。

## 自己承認した判断

- csv は Ruby 4.0 の既定の gem ではない。gem は足さない（G6）ので、配られている 3 ファイル 38,106 行の全部で確かめた形（どの項目も `"` で囲まれ、中に `"` が無い）だけを読む。合わない行は FormatError（R1）
- ローダーは 1,000 行ずつ `insert_all!`（1 行ずつでは全件が 10 分を超えた。いまは傷病名 35,716 行が 12.8 秒）。id はローダーで振る（R1）
- ICD-10 はマスターに名称が無いので、ICD-10 の体系での lookup と ICD-10 の値集合の expand は not_supported（HTTP は 400 `not-supported`）（R2・R3）
- validate_code は、渡された名称が違えば正しくない。廃止の病名は正しくない（R2）
- HTTP の応答の形: $lookup の 404・400、$expand の `standaloneForbidden`（R5 の property）、$validate-code はいつも 200（R3）

## 入ったもの（main）

| 段 | Issue | PR | merge commit | main の CI |
|---|---|---|---|---|
| 1 表とローダー | #322 | #326 | `ff93ac7` | run 46254988753 success |
| 2 lookup・expand・validate_code | #323 | #327 | `971aac5` | run 46256243073 success |
| 3 FHIR の形の HTTP | #324 | #328 | `993ea55` | run 46257253842 success |

- 全 suite（1〜3 段を積んだ枝、手元）: 1083 examples, 0 failures, 2 pending
- 計画書 `docs/design/terminology-service-plan.md` に、回答で決まったこと、配られたファイルの実測、JP Core 1.2.0 の URI の表（4.6 節）を書いた

## 実測で分かったこと

- 旧傷病名管理ファイルの行は、病名管理番号が空（移行先病名管理番号はある）。廃止の病名は、傷病名コードでだけ引ける
- 傷病名マスターの廃止年月日は、全部 `99999999`（廃止の病名は旧傷病名管理ファイルにだけある）

## 残り

- 4 段（帳票の検索入力、`Opt::InputKind` のつなぎ込み、修飾語の保存）は、病名登録の OPT が届いてから（R-20261129-10 の「進め方」）
- まだ読んでいない: 仕様説明書の別紙 1-2（傷病名マスターの収載内容の変更等に関する取扱い）、移行対応テーブルの並び
