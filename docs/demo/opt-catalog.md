# OPT fixtureカタログ

`spec/fixtures/opt/`配下の全OPT fixtureを実測で列挙する。fixture悉皆・MANIFEST的な
記録はこのファイルに統合し、他所に分散させない。

## 特記: rails demo_assetsとAnlage fixtureの名称衝突に注意

openehr-railsの`demo_assets/templates/problem_list.opt`と、Anlageの
`spec/fixtures/opt/ProblemList.opt`は**別物**（大文字小文字以外は同名だが中身が違う）。
混同すると重大な誤りにつながるため必ず区別すること:

| | rails `problem_list.opt` | Anlage `ProblemList.opt` |
|---|---|---|
| sha256 | `6c0d5d4f582dd83d01064bd78132a5a4031b1b788583b3d48cb8fd26179ceb97` | `b821b98beebfba9e758cc0429a91bb98aedb7d50de684424f0eb58d51e4a47c1` |
| 言語 | en | ja |
| term_bindings/C_CODE_REFERENCE | 0件 | 1件（WP1カード1・WP2 value_set_bindingの根拠） |
| Anlageでの使用 | **未使用**（取り込んでいない） | WP0〜WP2で使用中 |

## カタログ本体

| ファイル | sha256 | 言語（実測） | 役割 | 状態 | form_capability（`#36`、登録時に builder のドライランで判定） | 出所 |
|---|---|---|---|---|---|---|
| `CardiologyEncounter.opt` | `57e6e93ec301d5f4dda779285ca48646a5ba0dad7662622672b4fd67aa07736b` | ja | WP1/WP2 サンプルカード3（収縮期血圧）。term_bindings（SNOMED-CT）実例 | 凍結 | saveable | CKM公開archetype、Archetype Designer経由で人間作成（2026-08-22） |
| `LabResultReport.opt` | `414bbd49996f5dfd2da5a3374ced6ada7e7fc32405a883d8f51808bb00554743` | ja | WP1/WP2 サンプルカード2（検査値、埋め込みCLUSTER実例）。DV_QUANTITY制約は暫定（単位・値域なし） | 改訂待ち（単位・値域入り版を人間へ依頼中、`pathcards-schema-v1.md` 4節-3） | **saveable**（`#38` で埋め込み CLUSTER 一段に対応。単位は自由入力＝OPT に units リスト無し） | CKM公開archetype、AD経由で人間作成（2026-08-22） |
| `ProblemList.opt` | `b821b98beebfba9e758cc0429a91bb98aedb7d50de684424f0eb58d51e4a47c1` | ja | WP1/WP2 サンプルカード1（傷病名、C_CODE_REFERENCE/value_set_binding実例）。ローカルcode_list実例（at0073） | 凍結 | saveable | CKM公開archetype、AD経由で人間作成（2026-08-22） |
| `patient_blood_pressure.opt`（template_id は **`patient_blood_pressure.v1`**、ファイル名と不一致。実測 2026-10-12） | `9f1f679fcf9d2737d9f537b3e256f42c97e875c3fef9e835a54e9c1d415826e4` | en | 全spec一括緑化用fixture（`skoba/anlage#3`解消）。term_bindings（SNOMED-CT）4件・血圧archetype | 凍結 | saveable | openehr-rails demo_assets（commit `0028e0c32fc4331f51565d708f6e9f485ea315a3`、2026-07-29）からコピー |
| `bmi_calculation.opt` | `0685493a24ec3f12ca5f342b8c71b5bd24f1a18fc97e480ea8bb3df090bde7ce`（2026-11-28、先頭の注釈の `--` を直した。R-20261128-13。前は `d80e2ea6…c9baea`。要素は同じ） | en※ | `skoba/anlage#5`案Aシード用途（`openEHR-EHR-OBSERVATION.height.v2`実archetype構造）。LOINC code_binding実例 | 凍結（AQLのpath照会用途限定。ラベル翻訳検証には未使用） | saveable（body_mass_index の単位は 2 択 select） | openehr-rails demo_assets（commit `0f88392d7c890a39fa82bebf26f42410d5c9b9af`、2026-06-26）からコピー |
| `jp_referral.opt`（**fixture・golden 済み v0.2**、`spec/fixtures/opt/`＋`spec/fixtures/pathcards/jp_referral.golden.json`（26 カード、v1.2）。dev DB id=6・`1.0.1`・active、id=5・`1.0.0`・superseded） | fixture `5ffc7e6dac891d9263c8360cc8380c4861b22293a59c71cc967e203322d4f924`（出所ヘッダ分だけ上流と異なる。上流 `jp_referral.opt` = `99abe4e3e1e5a494805764f3565593b2a0d0482f619917266ab46a22d025c659`。v0.1 は fixture `48e20a3f…`／上流 `99d474f8…`、git 履歴） | ja（実測。term_definitions は ja のみ・26 カード全て ja ラベル） | 診療情報提供書 v2（jp_referral）v0.2: v0.1 の 13 ルート構成に、傷病名の ICD-11 代替制約（at0002 DV_CODED_TEXT + value_set_binding）・発症日時 at0077・診断確度 at0073（code_list 3）を追加、コメント要素 2 件削除、紹介目的 at0062 の説明に主訴を包含。骨格契約 `docs/design/referral-v2-inventory.md` **v2.1**（§7 追記）。受入 goal `skoba/anlage#23`。改版差分は `docs/reports/referral-intake-log.md` R10 | **fixture・golden 済み v0.2**（版管理: ファイル名固定、受入版ごとに差し替え・golden 再生成・intake-log に差分記録。既知の欠落: 処方・アレルギー・「依頼内容」改名・患者 CLUSTER＝v0.3。保存経路 `#30`、検索の superseded 重複 `#32`、clinical_synopsis のルート別改名が畳み込まれる件は R10 4 節） | saveable（2026-11-24。`#80` SECTION、`#30` INSTRUCTION、`#117` 複数ルートの区別。それまでは preview_only） | `skoba/openehr-templates-jp`@`09187226bd735246a36044597935b4c891a74c7b`（`jp_referral.opt`・AD ソース `jp_referral.t.json` sha256 `453db4d5…0a736`、AD リポジトリ openEHR-templates-jp）。人間が Archetype Designer で新築・改版（2026-09-25、AD 系）。アーキタイプ ja 訳は `openehr-japanese-translation`@`e552c0a5…6293`（Sprint A、人間報告）。系譜元 `skoba/mml` `mml_referral.opt`（取り込み見送り: R1・`docs/backlog.md` 8項） |
| `jp_problem_list.opt` | fixture `4dc290a3ee5ad5db2814100c9ca49bae37fdc9f609c5c8bc76b2e8606fc1b41a`（出所ヘッダ分だけ上流と異なる。上流 `0d427356a4ec6065a368fdc74e166c5cefd19abfd8ec15a4caf0e56fd31eb4f2`） | ja | 病名登録の帳票と 1 号用紙の中段（`skoba/anlage#365`、`docs/design/form1-disease-list-plan.md`）。転帰と適用保険の CLUSTER を持つ。病名は傷病名マスターの値集合（DV_CODED_TEXT）と自由記載（DV_TEXT）の両方（`skoba/anlage#369`）。プロブレム・診断は 0..* だが、帳票は 1 件ぶんを組む | fixture 化済み | saveable | `skoba/openehr-templates-jp`@`6122a6c`（sem_ver 0.3.1）。人間が Archetype Designer で作成（2026-12-25） |

※ `bmi_calculation.opt`は言語宣言（archetypeレベル）はenだが、`at0013`（判定）のterm_definitionsのみja訳が混在している（`spec/fixtures/opt/bmi_calculation.opt:1678`実測。WP4評価データq09「BMI判定」がこのjaラベル経由で成立することを確認、`docs/reports/wp4-log.md`参照）。

## 状態の凡例

- **凍結**: 現行のまま使用継続。改訂予定なし
- **改訂待ち**: 人間からの改訂版供給を待っている（差し替え予定あり）
- **新規予定**: まだ存在しないが、供給を依頼中の新規fixture
- **AD 組み立て中**: 人間がArchetype Designerで組み立て中の新規テンプレート（初版OPTの納品待ち。納品後は診断ドロップ→fixture化の順で本表を更新する）
- **form_capability**（列）: `saveable`＝フォームから保存できる／`preview_only`＝builder が扱えない形（閲覧専用・「保存は未対応（#30）」を明示、`#36`）。登録時のドライランで判定し web_template に保存。判定規則を変えたら `rake templates:rebuild_web_template`
- **fixture 化済み vN**: `spec/fixtures/opt/` に収載済み（出所ヘッダ付き）。ファイル名は固定し、受入版ごとに差し替え・golden 再生成・intake-log に差分記録する（git 履歴が系譜）

## 未消化タスクの統合先

- fixture悉皆・MANIFEST的な確認作業は本カタログの更新で消化する（別文書は作らない）
- gem側（openehr-rails）自身のdemo_assets MANIFEST整備は、Anlageの管轄外。12月世界公開準備のbacklogへ委ねる（`docs/backlog.md`参照）

## 運用注記: パスカード生成には登録経路が影響する

`Template.build_from_opt_xml(...).save`等の直接model save（`TemplatesController#create`
を経由しない登録）は、`Opt::PathcardExtractor`のフックが発火しないため`templates.pathcards`
が未生成のまま残る（`skoba/anlage#12`, WP3 explore実測、`docs/reports/wp3-log.md` R1）。
実演相当のパスカード生成を確認したい場合は、必ずドロップゾーン経由（`POST /templates`）で
登録すること。開発DBで生成漏れが見つかった場合は`rake pathcards:backfill`で補完できる。field の導出規則（`input_kind`／`rm_type_alternatives`、`skoba/anlage#33`）を変えた後の登録済みテンプレートは、同一 checksum の再投入では再構築されないので `rake templates:rebuild_web_template`（`pathcards:backfill` と対の運用ツール）で web_template を再導出する。

デモの既知の初期状態（fixture 5 件を active で登録、jp_referral は壇上登録）は `rake demo:reset` で作る（`skoba/anlage#47`、`docs/demo/setup.md`）。dev DB の id は環境ごとに違うので、spec・台本・docs は template_id で参照する（裁定 2026-10-12）。
