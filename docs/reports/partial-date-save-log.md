# 進行の記録: 月まで・年までの日時を、帳票から保存する（`skoba/anlage#344`）

裁定 ID: R-20261130-3 の書く側 3（ゲート報告 `docs/reports/partial-date-gate.md` の 1 節、案 1）。

## R1（2026-11-30）Red と Green

- 引く側の実測（main `c0ab8e6`）: ProblemList の発症日時（at0077、DV_DATE_TIME）に `2025-10`・`2025` を入れると、`Opt::FormValidator` は通るが、
  保存で `ArgumentError: format invalid`。出どころは `Opt::CompositionBuilder#dv_date_time_partial` の `T00` を付ける回り道
- **Red**（main、openehr 2.12.0）: 4 examples, 3 failures。どれも `klass.new(value: "#{value}T00")` で `ArgumentError: format invalid`
  - `spec/requests/compositions_partial_date_spec.rb:21`（月まで）・`:25`（年まで）。`:29`（日付だけ）は通る
  - `spec/lib/opt/composition_builder_spec.rb:148`（月まで・年まで、DvDateTime のまま）
- **Green**: `dv_date_time_partial` を `DvDateTime.new(value: value)` だけにした（注釈の撤去の条件のとおり）。上の 2 ファイル 45 examples, 0 failures
- 進行の記録は `docs/reports/v0.2.1-log.md` ではなく、このファイルに書く（版上げの PR #343 と、同じ行への追記で競合しないように）
- 全 suite（手元、system spec を含む）: 1107 examples, 0 failures, 2 pending
