# 用語サービスの進行記録

裁定: R-20261129-9 の 3（計画）、R-20261129-10（ゲートへの回答。1〜3 段を進める）。計画書: `docs/design/terminology-service-plan.md`。

## R1（2026-11-29）1 段: 表とローダー（`skoba/anlage#322`）

- マスターのファイルを取った（G7）。取ったファイルは scratch に置き、リポジトリには置いていない:
  - 傷病名マスター `b.zip`（`b_20260601.txt`、SHA-256 `a8ef89cb…`）、修飾語マスター `z.zip`（`z_20260601.txt`、`9d5d505b…`）、
    旧傷病名管理ファイル `hb_20260601.zip`（`a4861762…`）。どれも令和 8 年 6 月 1 日の配布
- 実測（計画書 4.2 節に書いた）: Windows-31J・CRLF、どの項目も `"` で囲まれる（3 ファイル 38,106 行）。項目の数は 46・19。
  旧傷病名管理ファイルは、変更区分が全部 9 で、病名管理番号が空（移行先病名管理番号はある）
- fixture: 配られたファイルから行をそのまま抜き出した（`spec/fixtures/terminology/`。先頭のコメントに出どころと版）。
  傷病名 7 行（0000999 未コード化傷病名、2500015 ２型糖尿病、2503005 糖尿病性腎症〔ICD-10 が 2 つ〕、4139007 狭心症、8833421 高血圧症、
  8290015 骨折〔単独使用禁止区分 01〕、8830496 一眼半水平注視麻痺症候群〔廃止の病名の移行先〕）、旧傷病名 2 行（3489034〔移行先あり〕、7450008〔移行先なし〕）、
  修飾語 3 行（2049 左、4012 急性、8002 の疑い）。改行を変えないよう `.gitattributes` に `-text`
- **Red**: `bundle exec rspec spec/lib/terminology spec/tasks/terminology_spec.rb` → `NameError: uninitialized constant Terminology`（0 examples, 2 errors occurred outside of examples）
- **Green**: 14 examples, 0 failures
- csv は Ruby 4.0 の既定の gem ではなく、bundle にも無い（`LoadError: cannot load such file -- csv`）。gem は足さない（G6）ので、3 ファイルの全行で確かめた形
  （どの項目も `"` で囲まれ、中に `"` が無い）に合わせた読み方にし、合わない行は FormatError
- **Refactor**: 1 行ずつ `create!` では、傷病名の全件が 10 分を超えた（止めた）。1,000 行ずつ `insert_all!` にして、傷病名 35,716 行（廃止 8,032）が 12.8 秒、
  修飾語 2,390 行が 3.5 秒（手元の development の DB）。id はローダーで振る（SQLite は RETURNING の並びを約束しない）。spec は緑のまま
- 全件で確かめた例: 糖尿病性腎症（2503005）に、病名管理番号 20071578・傷病名コード 2503005・病名交換用コード MEF5・ICD-10 E142（icd10_1）・N083（icd10_2）の 5 つの組

## R2（2026-11-29）2 段: lookup・expand・validate_code（`skoba/anlage#323`）

- 値集合の URI は JP Core 1.2.0 の binding（`app/lib/terminology/value_sets.rb`。元の HTML で 7 つを確かめた）。どれも、同じ名前のコード体系のすべてのコード
- **Red**: `bundle exec rspec spec/lib/terminology/operations_spec.rb` → 17 examples, 17 failures（`NameError: uninitialized constant Terminology::ValueSets`、
  `NoMethodError: undefined method 'lookup' for module Terminology`）
- **Green**: `spec/lib/terminology` 29 examples, 0 failures
- 判断（自己承認。計画書 3.1 節の範囲）:
  - ICD-10 は病名の属性。マスターに ICD-10 の名称は無いので、ICD-10 の体系での lookup と、ICD-10 の値集合の expand は not_supported
  - validate_code は、名称を渡されて違えば正しくない（理由と正しい名称を返す）。廃止の病名は正しくない（移行先の名称を理由に書く）
  - ICD-10 の組に `basis: "base_disease"`（修飾語の無い病名の分類。G3）
  - 修飾語の前置・後置は、修飾語コードの範囲（仕様説明書: 0001〜7999 は接頭語、8000〜8999 は接尾語）
- 全件（傷病名 35,716 行）での検索（手元の development、5 件ずつ）: 「とうにょう」50 ms、「糖尿病」24 ms、「こっせつ」46 ms、「心筋梗塞」40 ms、「ずつう」39 ms。
  前方一致が先に来る（「ずつう」→ 頭痛、一次性運動時頭痛 …）

## R3（2026-11-29）3 段: FHIR の形の HTTP（`skoba/anlage#324`）

- `GET /fhir/r5/CodeSystem/$lookup`・`GET /fhir/r5/ValueSet/$expand`・`GET /fhir/r5/ValueSet/$validate-code`（G6 で承認した URL 3 つ）。2 段の口だけを呼ぶ。読むだけ。Basic 認証は、いまのミドルウェアのまま
- **Red**: `bundle exec rspec spec/requests/fhir_terminology_spec.rb` → 8 examples, 8 failures（経路が無く 404 など）
- **Green**: 8 examples, 0 failures（`spec/lib/terminology` と合わせて 37 examples, 0 failures）
- 判断（自己承認。計画書 3.2 節の範囲）:
  - $lookup: マスターが入っていない・コードが無いは 404、扱わない体系（ICD-10）は 400 `not-supported`、system・code が無ければ 400 `required`（OperationOutcome）。
    ほかの体系のコードは `property`（code は `coding`、ICD-10 は `icd10_1`・`icd10_2` に `basis`）、カナは `designation`
  - $expand: マスターが入っていなければ、候補の無い ValueSet（200）。修飾語との組み合わせが必須の印は、R5 の `expansion.property`・`contains.property`（`standaloneForbidden`）
  - $validate-code: いつも 200 の Parameters（`result`・`message`・`display`）
