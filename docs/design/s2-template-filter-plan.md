# テンプレートで絞る問い合わせ（クエリビルダー）

裁定 ID: R-20261129-4（計画）、R-20261129-12（6 節への回答。案 A で進める）。Issue: `skoba/anlage#330`。状態: 実装した（8 節に、実装で分かったこと。8.2 は、R-20261130-1 でイに決まった）。

- 基準点: anlage main `0bd06d9`（openehr 2.9.0、openehr-rails 0.15.0）
- 関連: クエリビルダー（`docs/design/s2-query-builder-plan.md`）、版をまたいで引く（`docs/design/s2-cross-version-plan.md`）、
  説明の確かめ（`docs/reports/s4-explanation-check.md` 3.2）、説明の文（`skoba/anlage#313`）

## 1. ねらい

同じアーキタイプが、いくつものテンプレートに出る（例: `openEHR-EHR-EVALUATION.problem_diagnosis.v1` は ProblemList と jp_referral）。
クエリビルダーは、アーキタイプで引くので、どのテンプレートの記録も 1 回で引ける。これは、決めたとおりの動き
（`docs/design/s2-query-builder-plan.md` 6.6 節の G1）。

一方で、「傷病名の一覧（ProblemList）に登録された傷病だけ」「紹介状に書かれた傷病だけ」のように、記録の出所で絞りたい場面がある。
いまは、出所の列（「テンプレートも表示する」）を足して、目で分けるしかない。「このテンプレートの記録だけ」を選べるようにする。

## 2. いまの状態（実測）

- `QueryBuilder::Builder` は、テンプレートで絞る AQL を組まない。`template_id:` は、SELECT の先頭に
  `c/archetype_details/template_id/value` を足すだけ（`app/lib/query_builder/builder.rb:71-72`）。FROM は
  `FROM EHR e CONTAINS COMPOSITION c CONTAINS <RM 型> <変数>[<アーキタイプ ID>]`（同 74 行）
- 同じパスを WHERE に書いた AQL は、いまの lock の gem で実行できる。`demo_initial` の上で、
  `SELECT c/archetype_details/template_id/value, ev/data[at0001]/items[at0002]/value/value FROM EHR e CONTAINS COMPOSITION c CONTAINS EVALUATION ev[openEHR-EHR-EVALUATION.problem_diagnosis.v1]`
  に WHERE を足して実行した（2026-11-29。`OpenehrRails::Aql::Executor.execute`）:

  | WHERE | 行 | 出所の内訳 |
  |---|---|---|
  | （無し） | 18 | ProblemList 13、jp_referral 5 |
  | `c/archetype_details/template_id/value = 'ProblemList'` | 13 | ProblemList 13 |
  | `c/archetype_details/template_id/value = "ProblemList"` | 13 | ProblemList 13 |
  | `c/archetype_details/template_id/value MATCHES {'ProblemList', 'jp_referral'}` | 18 | ProblemList 13、jp_referral 5 |

- リンタ（`QueryBuilder::Linter`）は、このパスに error を出さない。info が出る:
  「変数 c（COMPOSITION）にアーキタイプの述語が無いので、パスは検査しない」（`app/lib/query_builder/linter.rb:117`）。
  いまも、出所の列を足すと同じ info が出る（SELECT の同じパス）
- 画面の状態は、URL のパラメータだけ（`app/controllers/queries_controller.rb` の `load_state`）。テンプレートに関わるものは
  `template_id=1`（出所の列）だけ
- 文で問うの説明（`NlQuery::Explanation`）は、`skoba/anlage#313` から、引く範囲を「テンプレートを問わずに引きます」と書く

### まだ確かめていないこと

- 版をまたいで引くとき（版ごとに AQL が分かれる）に、同じ WHERE を足した結果
- 置き換え済みの版のテンプレート（同じ `template_id` で、登録版が違う）で保存した記録が、`template_id` の一致でどう引けるか
- 記録に `archetype_details/template_id` が無い COMPOSITION（古い経路で入ったもの）があるかどうか。あれば、絞ったときに落ちる

## 3. 案

| 案 | 中身 | 判定 |
|---|---|---|
| A | 「引く記録のテンプレート」を選ぶ欄を足す。選ばなければ、いまと同じ（テンプレートを問わない）。選ぶと、WHERE に `c/archetype_details/template_id/value MATCHES {…}` を AND で足す | **推す** |
| B | 選んだカードのテンプレートで、はじめから絞る | 捨てる。G1（テンプレートを横断する）と逆になり、いまの URL の結果が変わる。評価の問いの正解の行も変わる |
| C | AQL は変えず、結果の行を画面で絞る | 捨てる。画面の AQL と、見えている行が食い違う。件数も合わない |

案 A の根拠: 2 節の実測（WHERE が実行でき、行が出所のとおりに絞られる）。いまの選択・URL・評価の問いは、何も変わらない（選ばないのが既定）。

## 4. 案 A の形

### 4.1 Builder

- `QueryBuilder::Builder.build(…, templates: nil)`。`templates` は、テンプレートの ID の配列。空・nil なら、いまと同じ AQL
- あるときは、WHERE の先頭に `c/archetype_details/template_id/value MATCHES {"<ID>", …}` を足す（ほかの条件と AND）
- ID は、索引（active のテンプレートのカード）にあるものだけを受ける。無い ID は `InvalidSelection`（文字列を、そのまま AQL に入れない）
- `QueryBuilder::Runner` は、`templates:` を Builder に渡すだけ。版をまたぐときは、版ごとの AQL に同じ WHERE を足す

### 4.2 画面

- 「表示する項目」の節の、「テンプレートも表示する」の近くに、チェックボックスの列:
  「引く記録のテンプレート」＋ そのアーキタイプのカードを持つ、active のテンプレートの名前（版をまたぐときは、引く版すべての分）
- どれも選ばないとき: 絞らない（いまと同じ）。URL のパラメータは `templates[]=<ID>`
- 選択肢が 1 つしか無いアーキタイプでは、欄を出さない（絞っても変わらない）
  → 2026-11-30 に改めた。選択肢が 1 つでも、欄を出す（8.2・8.3）
- 文言は `docs/demo/ui-vocabulary.md` に足す（同じコミット）

### 4.3 説明の文（文で問うから来たとき）

- 絞っていないとき: いまの文（「…を使った記録を、テンプレートを問わずに引きます。」）
- 絞ったとき: 「引く範囲: アーキタイプ <ID> を使った記録のうち、テンプレート <名前> の記録だけを引きます。」
- 「この項目の出どころ: テンプレート <名前>。」は、そのまま（選んだ項目の話で、引く範囲とは別）

### 4.4 文で問う（LLM）の選択には、まだ入れない

- LLM が返す選択（`NlQuery::SelectionParser`）に「テンプレートで絞る」を足すと、プロンプト、評価の問い、正解の行、測定の条件に関わる。
  この計画には入れない。まず、手で選ぶ欄だけ。文で問うから来た選択に、利用者が手で絞りを足すことは、できる（URL の状態なので）

## 5. テスト TODO（実装に進むとき。Red から）

Builder: 1.「templates が無ければ、いまと同じ AQL」 2.「templates が 1 つのとき、WHERE に MATCHES が入る」 3.「ほかの条件と AND でつながる」
4.「索引に無い ID は、組まない」 5.「どちらかを満たす（OR の組）と一緒のとき、括弧が崩れない」

Runner: 6.「demo_initial の上で、ProblemList だけに絞ると 13 行、絞らなければ 18 行」 7.「版をまたぐとき、版ごとの AQL に入る」

画面: 8. request spec（欄が出る、選ぶと AQL と結果が変わる、選択肢が 1 つなら欄が出ない） 9. 説明の文（絞ったときの言い方）

## 6. ゲートで問うこと

1. 案 A（選ばなければ絞らない）でよいか
2. いくつも選べる形（チェックボックス）でよいか。1 つだけ（選ぶ欄）のほうがよいか
3. URL のパラメータ `templates[]` を足すこと（公開している URL に、パラメータが増える。いまの URL は、そのまま動く）
4. 4.4（文で問うの選択には、まだ入れない）でよいか
5. 言い方: 「引く記録のテンプレート」「…のうち、テンプレート <名前> の記録だけを引きます。」

## 7. 範囲外

- 記録の文書の種類（COMPOSITION のアーキタイプ）や、記録の日付・書いた人で絞ること
- 置き換え済みの版のテンプレートを、登録版ごとに分けて絞ること（`template_id` は同じ。分けるには、別の手がかりが要る）
- 文で問う（LLM）の選択、評価の問い、測定の条件

## 8. 実装で分かったこと（2026-11-30。`skoba/anlage#330`）

実装は、4 節のとおり（Builder・Runner の `templates:`、画面の欄、URL の `templates[]`、説明の文）。文で問う（LLM）の選択には、入れていない。

### 8.1 索引に無いテンプレートの記録がある（実測）

- `demo_initial`（`rake demo:reset` の初期状態）では、紹介状（`jp_referral`）の記録が 5 件あるが、テンプレート `jp_referral` は
  登録されていない（壇上で登録する）。索引（active のテンプレートのカード）にあるテンプレートは 5 つ
  （CardiologyEncounter、LabResultReport、ProblemList、bmi_calculation、patient_blood_pressure.v1）
- 2 節の表（絞らないと 18 行、ProblemList に絞ると 13 行）は、AQL を手で書いて測ったもので、そのとおり。ただし、画面の選択肢は
  索引から作る（4.2）ので、紹介状のテンプレートを登録する前は、傷病のアーキタイプの選択肢が ProblemList の 1 つだけになり、
  欄が出ない（4.2 の「選択肢が 1 つしか無いアーキタイプでは、欄を出さない」）
- 4.2 の「絞っても変わらない」は、このときは当たらない（ProblemList に絞ると、18 行が 13 行になる）
- 実装は、計画のとおりにした（選択肢は索引から。1 つなら欄を出さない。索引に無い ID は組まない）。紹介状のテンプレートを登録すると、
  欄に 2 つ並び、絞れる

### 8.2 決めてほしいこと

登録されていないテンプレートの記録があるときの、欄の出し方。

| 案 | 中身 |
|---|---|
| ア | いまのまま（選択肢は索引から。1 つなら欄を出さない）。登録されていないテンプレートの記録は、絞る対象として選べない |
| イ | 選択肢が 1 つでも、欄を出す。「このテンプレートの記録だけ」は選べる。登録されていないテンプレートは、選べない |
| ウ | 選択肢を、記録にあるテンプレートから作る（そのアーキタイプの記録を引いて、テンプレートの ID を集める）。画面を出すたびに、問い合わせが 1 本増える |

引く側の推しは、イ（小さい。索引だけで決まる。登録されていないテンプレートは、登録すれば選べる）。

### 8.3 決まったこと: イ（2026-11-30。R-20261130-1）

- 選択肢が 1 つでも、欄を出す。選択肢は、これまでどおり索引（active のテンプレートのカード）から作る
- 項目を選ぶ前（選択肢が無いとき）は、欄を出さない
- 8.1 の「実装は、計画のとおりにした（…1 つなら欄を出さない…）」は、ここで改めた。紹介状のテンプレートを登録する前でも、
  傷病の項目を選ぶと欄に ProblemList が出て、絞れる（18 行が 13 行）

### 8.4 分かっている限界

- 登録されていないテンプレートの記録があることは、画面には出さない。欄に並ぶのは、索引にあるテンプレートだけ
- なので、登録されていないテンプレートの記録「だけ」を引くことは、画面からはできない（`demo_initial` の紹介状の 5 件。
  テンプレートを登録すれば、選べる）。絞らずに引いた結果には、これまでどおり入る
- 欄に並んだテンプレートをすべて選んでも、絞らないときと同じ行数になるとは限らない（登録されていないテンプレートの記録が外れる）
