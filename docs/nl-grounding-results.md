# Asking in sentences: results of the grounded vs. ungrounded measurement (skeleton)

Japanese version (supplementary): [`nl-grounding-results.ja.md`](nl-grounding-results.ja.md). If the two differ, this English version is authoritative.

**This is a skeleton; the measurement is still in progress.** Numbers are written only for the models that have been measured.
Cells that have not been measured say "not measured". The conclusion section will not be written until the API models are measured.

- What is measured: whether a question written in Japanese leads to a query that returns the expected rows. We compare letting the LLM
  write AQL (ungrounded and grounded) with letting the LLM only select items while the query builder writes the AQL
- Decided in advance (questions, arms, repeats, metrics): [`docs/reports/s4-runs/preregistration.md`](reports/s4-runs/preregistration.md) (in Japanese).
  Metrics and questions are not changed after seeing results
- Design: [`docs/design/s4-nl-aql-plan.md`](design/s4-nl-aql-plan.md) (in Japanese). Usage: [`docs/nl-query.md`](nl-query.md)

## 1. Method

| Item | Detail |
|---|---|
| Questions | 37 sentences (`spec/fixtures/evaluation/nl/nl_queries.yml`, reviewed by a human). Data is the initial state of `rake demo:reset` (5 templates, 18 path cards, 9 patients, 84 compositions) |
| Arms | n0 (dialect description only), n1 (+ list of archetype IDs), g_aql (+ card text; the LLM writes AQL), g_selection (card text; the LLM returns only a selection) |
| Repeats | 5 per question, arm and model |
| Primary metric | Row match (the returned rows equal the expected rows). Two value-paraphrase sentences are excluded from the primary numbers (35 sentences × 5 = 175 trials) |
| Counted separately | Overlooked (an answer that queried only one of the two blood-pressure archetype versions; counted neither as correct nor as incorrect) |
| Commit | Every model is measured at `a89771c` (openehr 2.9.0, openehr-rails 0.14.1) |
| Gold a013 | The measurement was done at the version before the values of gold a013 were replaced (the onset dates of its three rows were written as `2025-10-01T00:00:00Z` etc.; after openehr-rails 0.16.0 they are the text written in the record, `2025-10-01` etc.). The measured results are not changed |

## 2. Results (primary numbers; counts out of 175 trials)

| Group | Model | n0 | n1 | g_aql | g_selection | Record |
|---|---|---|---|---|---|---|
| Local | qwen3:4b (Ollama, CPU only, thinking turned off) | not run (as decided in advance) | not run | not run | **45 correct**, 21 overlooked, 67 incorrect, 8 rejected by the linter, 34 unparseable | [`2026-11-28-qwen3-4b`](reports/s4-runs/2026-11-28-qwen3-4b/report.md) |
| Local | A model on LM Studio | not measured | not measured | not measured | not measured | — |
| API | Claude Haiku 5.5 | not measured | not measured | not measured | not measured | — |
| API | Claude Sonnet 5.5 | not measured | not measured | not measured | not measured | — |

- Results of local models are reported as a separate group, not mixed with API models
- qwen3:4b (g_selection): of 35 questions, 6 were always correct, 22 always incorrect, 7 varied. Accuracy per repeat was 20–29 %.
  One run with a fixed seed ([`2026-11-28-qwen3-4b-seed1`](reports/s4-runs/2026-11-28-qwen3-4b-seed1/report.md)) had 10 correct out of 35 trials
- Please read counts, not percentages (there are only 37 questions; a difference of a few points means nothing)

## 3. Comparisons (not measured; to be written after the API models are measured)

- Grounded vs. ungrounded (n1 vs. g_aql): not measured
- How much the LLM is asked to do (g_aql vs. g_selection): not measured
- Breakdown of incorrect answers (unparseable, rejected by the linter, not executable, wrong rows): not measured

## 4. Limitations

- 37 questions, written from this application's path cards, over 5 templates. The same results cannot be assumed for other templates or other specialties
- The grounded arms receive every card in the index (18 cards). Search alone finds all the needed cards for 23 of the 37 sentences
- The local model is a single 4B model run on a machine without a GPU
- At present there are numbers for one local model and one arm only. Nothing can be said yet about differences between arms

## 5. How to reproduce

```
NAME=<name> ADAPTER=local ANLAGE_LLM_MODEL=qwen3:4b ARMS=g_selection REPEATS=5 RESET=1 bundle exec rake evaluation:grounding
```

Adapters that call an external API run only with `EXTERNAL=1`. Records are written to `docs/reports/s4-runs/<name>/` (no keys are stored).
