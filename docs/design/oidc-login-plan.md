# OIDC ログインと、書いた人の記録: 計画

Issue: #376。状態: **案（承認待ち。コードは書いていない）**。2026-12-26。

- 基準点: anlage main `0003765`（openehr 2.12.0、openehr-rails 0.17.0）
- 前提: skoba/openehr-rails#151（変更者と作成者を commit ごとに渡す道。計画は同リポジトリの `docs/design/151-committer-composer-plan.md`）
- 「実測」は anlage のツリーと `Gemfile.lock` が指す gem を読んだ結果、または実行した結果。それ以外は「未確認」と書く

## 1. ねらい

職員が外の ID 基盤でログインし、記録に「だれが書いたか」が残る。Anlage が持つのは、職員の ID、当時の氏名、役割だけにする。
パスワード、二要素認証、パスワードの再発行、アカウントの凍結は ID 基盤に任せる。

## 2. いまの状態（実測）

- 利用者の区別が無い。守りは、環境変数を与えたときだけかかる全体の Basic 認証 1 組（`lib/middleware/optional_basic_auth.rb`、`docs/design/basic-auth-plan.md`）
- engine（`/openehr`）の入口は `OpenehrRails.authenticate_with` の hook（`config/initializers/openehr.rb`）。Basic 認証を与えたときは何もしない hook を渡している
- セッションに持つのは選んだ患者だけ（`session[:ehr_id]`、`app/controllers/application_controller.rb:13-17`）
- 保存、修正、削除は `Opt::RmCompositionCommitter.call` と `OpenehrRails::Rm::CompositionCommitter.delete`（`app/controllers/compositions_controller.rb`）。どちらも書いた人を受け取らない
- 作成者は `Opt::CompositionBuilder` が `OpenehrRails.default_composer_name` から作る（`app/lib/opt/composition_builder.rb:58`）。既定は `unknown`
- 版の変更者は gem が同じ既定値で書く。openehr-rails `e6a3486` で確かめた結果は、作成者を渡しても保存されず、変更者は常に `unknown`
- DB は SQLite（`config/database.yml`）。職員の表は無い

## 3. 方針

1. **OpenID Connect の認可コードの流れ（PKCE つき）でログインする。** ID 基盤は 1 つ、設定は環境変数で与える
2. **設定が無ければ、いまと同じ。** 試用と開発の入口を残す。Basic 認証もそのまま残し、OIDC と両方を与えたら起動を止める
3. **職員の表を Anlage に置く。** 列は、職員 ID（UUID）、表示名、役割、ID 基盤の発行者（iss）と利用者番号（sub）、有効かどうか、最後のログイン時刻。パスワードの列は作らない
4. **記録に書くのは職員 ID と当時の氏名。** iss と sub は職員の表の中だけに置き、記録には書かない。ID 基盤を替えても記録は読める。職員 ID は、あとで demographics の PERSON の uid にそのまま使う
5. **役割は 3 つ: 閲覧、記録、管理。** 役割は Anlage の中で管理が付ける。はじめてログインした人は役割なしで、何も見えない
6. **最初の管理は環境変数で名指しする**（iss と sub の組）。表が空のままでは、役割を付けられる人がいないため
7. **二要素認証は ID 基盤の設定で行う。** Anlage は方式を持たない

## 4. 役割と操作

| 操作 | 閲覧 | 記録 | 管理 |
| --- | --- | --- | --- |
| 患者と記録を見る、検索する | できる | できる | できる |
| 記録の保存、修正、削除 | できない | できる | できる |
| 患者の作成 | できない | できる | できる |
| テンプレートと定義の組の登録、engine の管理画面 | できない | できない | できる |
| 職員の役割を変える | できない | できない | できる |

- anlage の controller は `ApplicationController` の `before_action` で確かめる
- engine は `OpenehrRails.authenticate_with` の hook で確かめる。engine が渡す範囲（`:admin`、`:rest_api`、`:fhir`）ごとに、要る役割を決める
- `/up` はかけない（いまと同じ）
- **API（`/openehr/v1`、FHIR）は、この計画ではログイン済みのブラウザのセッションだけを通す。** 機械どうしのトークン認証は 8 節の後の段

## 5. 書いた人を記録に渡す

- ログイン中の職員から、gem の「人」の値（氏名、職員 ID、名前空間 `anlage-staff`）を作る
- 作成者: `Opt::CompositionBuilder` の `composer` に、その値を入れる
- 変更者: 保存、修正、削除の commit に、その値を渡す
- 版の履歴の画面（`app/views/compositions/show.html.erb`）に、変更者の列を足す
- OIDC の設定が無いときは、いまと同じ（`unknown`）
- **この節は、skoba/openehr-rails#151 を含む版が RubyGems に出てから実装する。** 未リリースのコードには依存しない。gem の API 名は、出た版のソースで確かめてから使う

## 6. セッション

- ログインの成功時にセッションを作り直す（固定化の防止）
- 操作が無いときの時間切れ。長さは設定で、既定は 30 分
- ログアウトは Anlage のセッションを消す。ID 基盤側のログアウトへ送るかは設定で選ぶ
- ログインの開始は POST だけにする（`omniauth-rails_csrf_protection`）

## 7. 依存と migration（どちらもゲート）

### 7.1 gem の追加

| gem | 版（2026-12-26 の RubyGems） | 役割 |
| --- | --- | --- |
| `omniauth_openid_connect` | 0.8.2（2026-11-30 公開） | OIDC のログイン |
| `omniauth-rails_csrf_protection` | 2.0.1 | ログイン開始の CSRF 対策 |

実測: anlage の `Gemfile` の写しにこの 2 つを足して `bundle lock` を実行すると、解決できた。増える gem は
omniauth 2.4.3、openid_connect 2.5.0、rack-oauth2 2.3.0、json-jwt 1.17.2、faraday 2.17.0、rack-protection 4.2.2、
hashie、bindata、aes_key_wrap、attr_required、swd、webfinger、validate_url など。
同じ実行で nokogiri と mini_portile2 の行も変わった。原因は調べていない（未確認。実装の前に調べる）。

未確認: `omniauth_openid_connect` の設定の書き方（discovery、PKCE、claim の取り出し）。gem のソースで確かめてから使う。

採らなかった案:
- **Rails 8 の認証の生成器**: パスワードを Anlage が持つ形になる。方針に合わない
- **devise と omniauth**: devise の機能（パスワード、再発行、凍結）を使わないのに、持ち込む量が大きい
- **前段のプロキシ（oauth2-proxy など）で認証し、ヘッダーで利用者を受ける**: gem は足さずに済むが、動かす部品が 1 つ増え、
  ヘッダーを信じる構成の誤りがそのまま穴になる。大きな施設の構成としては残す価値があるので、8 節に書く

### 7.2 migration

`staff_members` の表を 1 つ足す。既存の表は変えない。iss と sub の組に一意の索引、職員 ID に一意の索引。

## 8. この計画に入れないもの（後の段）

- 代行入力（作成者と変更者が別の人）と、確定の操作（署名）
- 閲覧の記録
- API のトークン認証（SMART on openEHR は 2026-12 時点で開発中の扱い）
- 役割を ID 基盤の属性（グループなど）から決めること
- 前段のプロキシで認証する構成
- 患者自身のログイン
- 職員の表を demographics サービスへ移すこと

## 9. 承認で決めたい点

1. **gem を 2 つ足すこと**（7.1）
2. **migration を 1 つ足すこと**（7.2）
3. **役割を Anlage の中で付けること**（3 の 5）。ID 基盤の属性から決める形は後の段にする
4. **OIDC を入れたとき、API はブラウザのセッションだけを通すこと**（4 節）。いま Basic 認証で API を使っている利用があるなら、
   その利用は OIDC に切り替えるまで Basic 認証のままにしてもらう

## 10. 切り方

| 段 | 中身 | 待つもの |
| --- | --- | --- |
| 1 | gem の追加、ログインとログアウト、職員の表、時間切れ。設定が無ければ素通し | 9 の 1 と 2 の承認 |
| 2 | 役割の確かめと、管理が役割を付ける画面 | 段 1 |
| 3 | 作成者と変更者を渡す、版の履歴に出す | openehr-rails#151 を含む版の公開 |

## 11. テスト（Red から）

- 設定なし: すべての画面がいまと同じに動く（regression pin）
- 設定あり: 未ログインはログインへ送られる。OmniAuth のテスト用の応答でログインでき、職員の行ができる
- 同じ iss と sub の 2 度目のログインで、行が増えない
- 役割なしは何も見えない。閲覧は保存できない。記録はテンプレートを登録できない（request spec）
- 時間切れのあとはログインへ送られる
- OIDC と Basic 認証を両方与えたら起動が止まる
- 段 3: 2 人の職員が同じ記録を作成、修正すると、版の履歴に 2 人の氏名が出る（system spec）
- 職員の表にパスワードの列が無い

外の ID 基盤は、テストでは OmniAuth のテストモードで置き換える。実物の ID 基盤との通しの確認は、手元の手順として文書に書く。

## 12. 文書

- `docs/known-limitations.md` の 1 を書き直す
- README に、設定する環境変数と、ID 基盤に登録する戻り先の URL を書く
- `changelog.d/376-oidc-login.md`
