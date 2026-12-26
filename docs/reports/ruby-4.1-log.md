# Ruby 4.1.0 への更新の記録（`skoba/anlage#372`）

## R1（2026-12-26）4.1.0 での互換性と net-protocol

クラウドのコンテナで実測。Ruby は `ruby/ruby-builder` の 4.1.0 と 4.0.10、main `85befa2`。

- system spec を除く suite を 3 つに分けて 4.1.0 で実行: 1122 examples, 33 failures, 2 pending
- **Red**: 33 件のうち 32 件は `NameError: uninitialized constant Net::ReadLimitExceeded`（LLM のアダプタ 3 つと中継の spec）。
  Ruby 4.1 付属の net-http 0.11.1 が、net-protocol 0.4.0 にある引数と定数を使う。lock は 0.2.2
- 残る 1 件（`spec/tasks/definitions_registry_spec.rb:22`）は、コンテナに `USER` が無いため。`USER` を入れると通る
- **Green**: `bundle update net-protocol --conservative` のあと、`spec/lib/llm`・中継・定義の組の spec は 4.1.0 で 102 examples, 0 failures。
  lock の差分は net-protocol の版と checksum の 2 行だけ
- 新しい lock は 4.0.10 でも動く（`spec/lib/llm`・中継・`spec/requests`: 379 examples, 0 failures）。4.0.10 に戻しても lock を戻す必要は無い
- system spec は CI で見る
- `ruby:4.1.0-slim` は Docker Hub に無い（registry の応答が 404。`4.0.10-slim` は 200）ので、`Dockerfile` と `config/deploy.yml` の注釈は変えていない
- nokogiri・sqlite3 などは、4.1 用のビルド済みの gem がまだ使えず、`bundle install` でソースからビルドされた。開発機にはコンパイラが要る
