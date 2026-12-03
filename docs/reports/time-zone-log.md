# 記録の時刻の時刻帯の進行記録（`skoba/anlage#291`。R-20261128-16 の 4）

## R1（2026-11-28）ゲート報告: 記録の時刻を、配備先の時刻帯つきで書く計画

- 種別: **ゲート報告**（利用者に見える変更で、人間が決める点を含む。裁定の 4 のとおり）
- 計画書: `docs/design/record-time-zone-plan.md`。実装は、まだしていない

### 自己承認した判断
- 無し（この PR は計画書と進行記録だけ。docs のみ）

### 実測（計画書の 1 節・3 節）
- 帳票の保存は、イベントの時刻・origin・context の start_time が、どれも `…Z`（`Time.zone` は UTC）。
  サンプルデータは、イベントの時刻と origin が `+09:00`、context の start_time が `…Z`（`Time` を gem に渡すので）
- `config.time_zone = "Asia/Tokyo"` の 1 行だけを入れた一時の worktree（`87d5f55`。openehr-rails 0.15.0）で、system を除く suite: 958 examples, 15 failures（9 ファイル）。
  一時の worktree の変更は、その 1 行だけで、commit せずに worktree ごと消した
- 15 例のうち、評価のゴールド v2 の a013（3 行、人間の専有領域）にかかわるものが 7 例。デモクエリの期待件数は変わらない
- 裁定の 4 は「記録の時刻は、UTC の Z つきで書かれる」としていたが、サンプルデータのイベントの時刻は、もう `+09:00`（`Demo::SampleCompositions::RECORDED_ZONE`）。`Z` なのは、帳票の保存と、すべての context の start_time

### 人間が決める点
1. 既定の値: `ANLAGE_TIME_ZONE` の既定を `Asia/Tokyo`（推す）にするか `UTC` にするか
2. 評価のゴールド a013 の 3 行: openehr-rails #92（AQL の SELECT が書いた文字を返す）を待って `2025-10-01` などに替える（推す）か、いま `+09:00` の形に替える
3. すでに保存された `…Z` の記録: 移行しない（推す）
4. openehr-rails への Issue の案（scaffold の記録の時刻を `getutc` で書く件）を起票するか

## R2（2026-12-03）実装: 時刻帯の切り替え（`skoba/anlage#346`。R-20261129-1、R-20261130-3 の書く側 4）

- 種別: 進行の記録（**自己承認**。承認済みの計画 `docs/design/record-time-zone-plan.md` 6 節と、R-20261129-1 の回答の範囲）
- 基準: main `e86c88b`（openehr 2.12.0、openehr-rails 0.16.0）。openehr-rails 0.17.0 への版上げ（PR #343）は人間のマージ待ちで、この変更は 0.17.0 に依らない

### 自己承認した判断
- 設定の式は `ENV["ANLAGE_TIME_ZONE"].presence || "Asia/Tokyo"`（計画の式は `ENV.fetch`）。空の文字を渡したときに起動で落ちないように。実測: `ANLAGE_TIME_ZONE=UTC bin/rails runner 'puts Time.zone.name'` → `UTC`
- 修正の版が引き継ぐ「書いた文字」は、gem の公開の読み出し（`to_canonical_hash` の context の start_time）から取る。gem の中の `RecordedTimes` は直接呼ばない。
  捨てた案: `OpenehrRails::Rm::RecordedTimes.recorded(head, :start_time)`（速いが、gem の内側の部品）
- 患者の画面の列は、新しい `Opt::RecordedTime.column`（見出しと位置）で読む。`Opt::RecordedTime.of`（修正の版と、修正できるかの判定が使う）は変えない。
  捨てた案: `of` が部分的な値を 0 時の `Time` として返す（修正の版が、部分的な値を、秒までの値に書き換えてしまう）
- 「.env の例」は `config/env.example` に置いた（`.gitignore` が `/.env*` を無視するので、`.env.example` は追跡できない。README に `docker run --env-file` の例として書いた）
- 画面の 1 か所は、患者の画面（「日付の時刻帯: Asia/Tokyo」）。日付の列がある画面で、レイアウト（引く側と共有）を触らない
- 時までの値（`2026-03-01T09`）は、`Time.zone.iso8601` が読めないので、これまでどおり記録の開始時刻の日の列（既知の制限 23 の残り）。裁定が挙げたのは、日まで・月まで・年まで

### 実測
- 設定の 1 行だけを入れて、system を除く suite: **1073 examples, 6 failures**（計画の 3.1 節は 0.15.0 で 15。#92 の版〔0.16.0〕で、評価のゴールド a013 にかかわる 7 例と、発症日の 2 例は、時刻帯によらなくなった）
  - `spec/demo/aql_queries_spec.rb:112`（デモクエリ 4 の行 `2026-03-15T00:00:00Z` → `2026-03-15T09:00:00+09:00`。件数は 1 のまま）
  - `spec/lib/opt/recorded_at_spec.rb:15`・`:23`、`spec/requests/record_versions_spec.rb:145`（イベントの時刻の文字）
  - `spec/requests/referral_date_query_spec.rb:32`・`:41`（紹介日 `2026-04-15T00:00:00Z` → `2026-04-15T09:00:00+09:00`）
  - 6 例とも、同じ時点の `+09:00` の文字に替えた。評価のゴールド本体は変えていない
- context の start_time: 0.16.0 は、`Time` で渡した値を、読むときの `Time.zone` で書く（`Time.use_zone("UTC")` で読むと `…Z`）。文字で渡すと、書いた文字のまま残る

### Red → Green
1. 設定: `expected: "Asia/Tokyo" got: "UTC"`、`expected: "2026-11-25T12:00:00+09:00" got: "2026-11-25T03:00:00Z"`（2 examples, 2 failures）→ Green（`b61962c`）
2. context の start_time と、時刻帯を 1 か所に: `Time.use_zone("UTC")` で読むと `got: "2026-11-25T03:00:00Z"`（新しい記録と、修正の版）、
   `recorded_date` が `expected: "2026-01-14" got: "2026-01-15"`（3 failures）。サンプルデータは、骨格から入れる紹介状 2 通が `2026-08-03T00:00:00Z`・`2026-05-12T00:00:00Z` → Green（`96bd0f8`）
3. 患者の画面の列: `expected: {"2026-03-01" => "3.5"} got: {"2026-03-09" => "3.5"}`、`{"2026-03" => "4.5"}`・`{"2026" => "5.5"}` も同じ、`Opt::RecordedTime.column` は NoMethodError（20 examples, 9 failures）→ Green（`b4cc79f`）
4. 画面の時刻帯: `#time_zone` が無く NoMethodError（1 failure）→ Green

### 文書
- 既知の制限: 5b は解消、23 は大部分を解消（残りは時までの値）、25 を足した（切り替えの前の `…Z` の記録は移行しない）
- README（英語・日本語）に時刻帯の節、`config/env.example`、`docs/demo/ui-vocabulary.md`、`docs/demo/aql-queries.md` のクエリ 4 の注意
- 手元では、関係する spec だけを回した（全 suite は、ほかの worktree と同時に回すと 30 分かかる）。合否は CI

### CI の赤と直し（2026-12-03）
- PR #347 の head `41f21c7` の CI run 47055172830: **1125 examples, 2 failures**（`spec/lib/aql_committed_date_time_spec.rb:23`・`:27`。`undefined method 'iso8601' for an instance of String`）。
  この spec は `recorded_at:` に文字を渡す（OBSERVATION の無い ProblemList なので、これまでは、文字がそのまま gem に渡っていた）。手元で全 suite を回さずに push したので、見落とした
- 直し: `recorded_at` が文字なら、その文字のまま渡す（`Opt::RmCompositionCommitter#written`）。手元で再現（2 failures）→ Green。system spec は、この run で落ちていない
