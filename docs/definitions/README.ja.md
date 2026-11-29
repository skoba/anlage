# 定義の育て方（手引き。骨組み）

[English](README.md)

Anlage の画面は、**定義**（YAML のファイル）で並べ替えられる。この手引きは、生成 AI を使って定義を書き、検査し、試し、動かすまでを、
例の組 [`example/`](example/)（`clinic_example`）1 つで通す順に書く。計画は [`docs/design/definition-layer-plan.md`](../design/definition-layer-plan.md)
（2.8 節）と [`docs/design/definition-registration-plan.md`](../design/definition-registration-plan.md)。

> 骨組みの段階。下のコマンドの出力は、anlage main `a8ea3df` の Docker で実際に出たもの（`docs/reports/acceptance-v0.3.0-log.md` の L 節）。
> 「まだ無いもの」の節に書いたところは、これから足す。

## 0. 前提

- 定義が参照できるのは、**登録済みのテンプレート（OPT）の項目だけ**。意味・型・単位・値集合・コードは、いつもテンプレートから引く。
  定義が決めるのは、並べ方と対応付け（どの部品をどこに置き、どの項目を渡し、どの画面へ進むか）
- 例は初期データ（`bin/rails demo:reset`）の 5 つのテンプレートを使う
- 認証が無いあいだ、定義の組の**書き込みは rake だけ**。画面（`/definitions`）は読むだけ

## 1. 定義の組の形

```
example/
  bundle.yml          # 組の目録: 組の id、版、使うテンプレート、画面、ロジック、最初の画面
  screens/
    patient_chart.yml # 患者の画面: 部品（problem_list、lab_table、time_series、records、buttons）の並び
    lab_entry.yml     # 検査結果の入力: 帳票の部品と、保存のあとに進む画面（then）
  logic/
    bmi_rules.yml     # 帳票のロジック（式と区分）。出どころとレビュー者が無いあいだは「案」
```

- 記録を引く部品には `from` が要る（テンプレートの項目、アーキタイプ、または全体から `from: { auto: true }`）
- ボタンは `open: { screen: … }`（画面へ）か、`open: { form: <template_id>, then: { screen: … } }`（帳票を開き、保存のあと画面へ）

## 2. 材料を取る（`definitions:context`）

```
bin/rails definitions:context            # Markdown。FORMAT=json で JSON
```

出力の先頭:

```
# 定義を書くための材料（rake definitions:context）

定義を書いたら `bin/rails definitions:lint DIR=<組のディレクトリ>` で検査する。参照できるのは、下のテンプレートの項目だけ。

## テンプレート

### CardiologyEncounter

| name | 見出し | 型 | 単位 | archetype_id | at-code |
|---|---|---|---|---|---|
| blood_pressure_at0004 | 収縮期 | DV_QUANTITY | mm[Hg] | openEHR-EHR-OBSERVATION.blood_pressure.v2 | at0004 |
...
```

続いて「部品」「検査」「スキーマ（JSON Schema）」「例」の節。この出力は、外の LLM に渡す前提で作ってある:
記録、患者と EHR の ID、bindings、用語のコード、値集合、OPT のファイルは入れない。

**生成 AI に頼むとき**: この出力と、作りたい画面の説明を渡し、`example/` と同じ形のファイルを書いてもらう。
（頼み方の文例は、骨組みのあとで足す。）

## 3. 検査する（`definitions:lint`）

```
$ bin/rails definitions:lint DIR=docs/definitions/example
定義の組 docs/definitions/example: エラー 0 件、案 1 件
logic/bmi_rules.yml: reviewed_by が無い。案として扱い、保存には効かない  [D8]
```

- 検査は D1〜D8: 書式、id の重なり、参照（候補つき）、部品と型、遷移先、到達、ロジックの入力と式、出どころとレビュー者
- エラーがあれば終了コード 1。案（D8 など）だけなら 0
- エラーの文には、直し方の候補が付く。生成 AI にそのまま返して、直してもらう

## 4. 流れを見る（`definitions:diagram`）

```
$ bin/rails definitions:diagram DIR=docs/definitions/example
flowchart LR
  screen_patient_chart["患者の画面"]
  screen_lab_entry["検査結果の入力"]
  form_LabResultReport[/"帳票 LabResultReport"/]
  screen_patient_chart -->|"検査結果を入力"| screen_lab_entry
  screen_lab_entry -->|"保存して患者の画面へ"| form_LabResultReport
  form_LabResultReport -->|"保存のあと"| screen_patient_chart
```

Mermaid のテキスト。同じ図は、登録のあと `/definitions/<id>` にも出る。

## 5. 下書きで登録する（`definitions:register`）

```
$ bin/rails definitions:register DIR=docs/definitions/example
組 clinic_example の版 0.1.0 を下書きで登録した（id 2）。案 1 件
$ bin/rails definitions:list
組 clinic_example
  0.1.0  draft
```

- 登録の前に検査が走る。エラーがあれば登録しない
- 同じ版を別の中身で登録しようとすると断られる。`bundle.yml` の `version` を上げる

## 6. 画面で見る（`/definitions`）

- `/definitions`: 組と版の一覧（状態「下書き」「動いている」「前の版」、いまのテンプレートでの検査の結果）
- `/definitions/<id>`: 検査の結果、遷移の図、前の版との差分、ファイルの中身

## 7. 試しに表示する（`?preview=`）

1. 患者の画面で「この患者を選ぶ」
2. `/definitions/<id>` の「この版を、患者 DEMO-01 の画面で試しに表示」
3. 患者の画面が `?preview=<id>` つきで開き、上に「下書き clinic_example 0.1.0 を試しに表示しています。ここから開いた帳票で保存すると、本当に保存されます。」

動いている画面は変わらない。下書きを使うのは、その URL の表示だけ。ただし、**ここから開いた帳票で保存すると、記録は本当に保存される**。
例では「検査結果を入力」→「保存して患者の画面へ」→ 保存すると、ボタンの `then` の画面（試しの表示のまま）に戻る。

## 8. 動かす・戻す（`definitions:activate`、`definitions:restore`）

```
$ bin/rails definitions:activate BUNDLE=clinic_example VERSION=0.1.0
組 clinic_example の版 0.1.0 を動かした
```

- 患者の画面にその組を使うのは、運用する人が `ANLAGE_DEFINITION_BUNDLE=clinic_example` を設定したときだけ（設定しなければ、組み込みの既定の画面）
- 版を動かす・戻すと、再起動なしで次の表示に届く
- 組に動いている版が無いとき、いまのテンプレートで検査に通らないときは、既定の画面と理由の文を出す（500 にしない）
- 戻す（`definitions:restore BUNDLE= VERSION=`）は、前の版の中身を**新しい版として足して**動かす。履歴は消えない

## 9. 版を上げる（育てる）

1. ファイルを直し、`bundle.yml` の `version` を上げる
2. 3（検査）→ 5（登録）→ 6（`/definitions/<id>` の「前の版との差分」で確かめる）→ 7（試し）→ 8（動かす）

## まだ無いもの

- ロジックの定義の有効化（D-6）: いまのロジックの定義は、出どころとレビュー者があっても、帳票には効かない（BMI の式は `config/form_behaviors.yml`）
- 2 つめの定義の組（U5）
- 画面からの登録・動かす・戻す（認証が入るまで rake だけ）
- 業務の流れの定義（計画の 3.2 節）と、時間の計測（4 節）
- 生成 AI への頼み方の文例と、検査を通る割合の測定
