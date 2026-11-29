# Growing definitions (guide, skeleton)

[日本語](README.ja.md)

Anlage's screens can be rearranged with **definitions** (YAML files). This guide walks through writing definitions with a generative AI,
checking them, trying them out and putting them into use, using one example bundle, [`example/`](example/) (`clinic_example`).
The plans are [`docs/design/definition-layer-plan.md`](../design/definition-layer-plan.md) (section 2.8) and
[`docs/design/definition-registration-plan.md`](../design/definition-registration-plan.md) (both in Japanese).

> This is a skeleton. The command output below is what anlage main `a8ea3df` printed in Docker (section L of
> `docs/reports/acceptance-v0.3.0-log.md`). The messages are in Japanese, as Anlage prints them; translations follow in brackets.
> Items under "Not there yet" will be added later.

## 0. Ground rules

- A definition can only refer to **fields of registered templates (OPTs)**. Meaning, types, units, value sets and codes always come from the template.
  A definition decides only arrangement and mapping: which component goes where, which field it gets, which screen comes next
- The example uses the five templates of the initial data (`bin/rails demo:reset`)
- Until Anlage has authentication, **bundles are written only through rake**. The screen (`/definitions`) is read-only

## 1. Shape of a bundle

```
example/
  bundle.yml          # the bundle's catalogue: id, version, templates, screens, logic, first screen
  screens/
    patient_chart.yml # the patient screen: components (problem_list, lab_table, time_series, records, buttons) in order
    lab_entry.yml     # lab result entry: a form component and the screen to go to after saving (then)
  logic/
    bmi_rules.yml     # form logic (formula and classes). A "draft" while it has no source and reviewer
```

- A component that reads records needs `from` (a template field, an archetype, or the whole store with `from: { auto: true }`)
- A button is `open: { screen: … }` (go to a screen) or `open: { form: <template_id>, then: { screen: … } }` (open a form, then go to a screen after saving)

## 2. Get the material (`definitions:context`)

```
bin/rails definitions:context            # Markdown; FORMAT=json for JSON
```

The start of the output:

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

[Material for writing definitions. After writing, check with `definitions:lint`. Only the template fields below can be referred to.]
It continues with sections on components, checks, JSON Schemas and examples. The output is made to be sent to an external LLM:
it contains no records, no patient or EHR ids, no bindings, no terminology codes, no value sets and no OPT files.

**Asking a generative AI**: give it this output and a description of the screen you want, and ask for files in the same shape as `example/`.
(Example prompts will be added after the skeleton.)

## 3. Check (`definitions:lint`)

```
$ bin/rails definitions:lint DIR=docs/definitions/example
定義の組 docs/definitions/example: エラー 0 件、案 1 件
logic/bmi_rules.yml: reviewed_by が無い。案として扱い、保存には効かない  [D8]
```

[0 errors, 1 draft note. bmi_rules.yml has no reviewed_by, so it is treated as a draft and does not affect saving.]

- Checks D1–D8: format, duplicate ids, references (with suggestions), components and types, transition targets, reachability, logic inputs and formulas, source and reviewer
- Exit code 1 when there are errors; 0 when there are only draft notes (D8 and the like)
- Error messages come with suggested fixes. Hand them back to the AI as they are

## 4. See the flow (`definitions:diagram`)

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

Mermaid text [patient screen → "enter lab result" → lab entry → "save and go to the patient screen" → form → "after saving" → patient screen].
The same diagram appears at `/definitions/<id>` after registration.

## 5. Register as a draft (`definitions:register`)

```
$ bin/rails definitions:register DIR=docs/definitions/example
組 clinic_example の版 0.1.0 を下書きで登録した（id 2）。案 1 件
$ bin/rails definitions:list
組 clinic_example
  0.1.0  draft
```

[Registered version 0.1.0 of bundle clinic_example as a draft (id 2). 1 draft note.]

- The check runs first; with errors, nothing is registered
- Registering the same version with different content is refused. Raise `version` in `bundle.yml`

## 6. Look at it on screen (`/definitions`)

- `/definitions`: bundles and versions (status draft / active / previous) and the check result against the current templates
- `/definitions/<id>`: the check result, the transition diagram, the diff from the previous version, the files

## 7. Try it out (`?preview=`)

1. On a patient screen, press "この患者を選ぶ" [select this patient]
2. On `/definitions/<id>`, follow "この版を、患者 DEMO-01 の画面で試しに表示" [try this version on DEMO-01's screen]
3. The patient screen opens with `?preview=<id>` and the notice "下書き clinic_example 0.1.0 を試しに表示しています。ここから開いた帳票で保存すると、本当に保存されます。"
   [Showing draft clinic_example 0.1.0 as a trial. Saving a form opened from here really saves it.]

The active screen does not change; the draft is used only for that URL. **A form opened from the preview really saves the record.**
In the example, "検査結果を入力" → "保存して患者の画面へ" → save returns to the button's `then` screen, still in preview.

## 8. Activate and restore (`definitions:activate`, `definitions:restore`)

```
$ bin/rails definitions:activate BUNDLE=clinic_example VERSION=0.1.0
組 clinic_example の版 0.1.0 を動かした
```

[Activated version 0.1.0 of bundle clinic_example.]

- The patient screen uses the bundle only when the operator sets `ANLAGE_DEFINITION_BUNDLE=clinic_example` (otherwise the built-in default screen)
- Activating or restoring a version reaches the next page view without a restart
- When the bundle has no active version, or fails the check against the current templates, the default screen is shown with the reason (never a 500)
- Restoring (`definitions:restore BUNDLE= VERSION=`) **adds the earlier content as a new version** and activates it. History is kept

## 9. Raise the version (grow it)

1. Edit the files and raise `version` in `bundle.yml`
2. Check (3) → register (5) → look at "diff from the previous version" on `/definitions/<id>` (6) → try (7) → activate (8)

## Not there yet

- Enabling logic definitions (D-6): a logic definition does not affect forms yet, even with a source and reviewer (the BMI formula lives in `config/form_behaviors.yml`)
- A second definition bundle (U5)
- Registering, activating and restoring from the screen (rake only until authentication)
- Workflow definitions (plan section 3.2) and time measurement (section 4)
- Example prompts for generative AI, and measuring how often AI-written definitions pass the check
