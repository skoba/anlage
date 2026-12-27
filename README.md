# Anlage

> **参照実装です。認証がありません。実在の患者のデータを入れないでください。外から届く場所で動かさないでください。**
> **This is a reference implementation without authentication. Do not enter real patient data, and do not expose it to an untrusted network.**
> All values in the sample data are synthetic and all patients are fictitious.

English | [日本語](README.ja.md)

Anlage (German: the primordium from which an organ develops) is a reference implementation of an
[openEHR](https://specifications.openehr.org/)-based EHR, written in Ruby on Rails.

## What it aims for

Anlage aims to be the primordium of any EHR. On top of the clinical models (openEHR archetypes and templates), it holds
logic, screens and flows, and user layers **as definitions, placed at runtime**. No code is generated and the server is not
restarted: an EHR changes shape the moment a definition is placed.

What runs today is the first of those layers: drop in an Operational Template, and a form, validation, persistence, AQL and
FHIR profiles come alive. Next come a patient screen that reads like a chart (a default screen that needs no definition, which a
definition can override) and logic that is registered together with a template.

It is built in four layers: [`openehr-ruby`](https://github.com/skoba/openehr-ruby) (RM/AM in pure Ruby) →
[`openehr-rails`](https://github.com/skoba/openehr-rails) (Rails integration, RM persistence, AQL) →
`openehr-rails-startup` (application generator) → **Anlage** (this repository).

## What works today

Each item is backed by specs in `spec/` (CI runs them on every push).

- **Template → form, validation, persistence.** Drop an OPT on the templates screen; the form is built from it at runtime,
  values are validated against its constraints and saved as an openEHR COMPOSITION
  ([`app/lib/opt/`](app/lib/opt/)). Templates with SECTION, INSTRUCTION and repeated roots save too (the referral letter
  `jp_referral`). Template detail, version history and diffs between versions.
- **Patients (EHR) and records.** Create a patient (an EHR), select it, and records are saved into its EHR. Records can be
  amended (openEHR versions), logically deleted, and read back in the form's layout.
- **Patient screen.** A patient's problem list, trends of quantities (line charts and tables), lab results as a table of
  analytes by date (with charts), and orders and referral letters, drawn as server-side SVG. A link opens the AQL console
  with a query for that patient's records.
- **Screen definitions.** The patient screen is laid out from a screen definition (YAML). An operator can register a bundle of
  definitions with rake (checked against the registered templates first), try a draft on a patient's screen (`?preview=`),
  activate or restore a version, and choose the bundle with `ANLAGE_DEFINITION_BUNDLE`. `/definitions` shows bundles, check
  results, the transition diagram and diffs (read-only). Guide: [`docs/definitions/README.md`](docs/definitions/README.md).
- **AQL.** An AQL console (from openehr-rails) over the RM graph, and a **query builder**: find an item by words, add it to the
  columns or conditions, and an AQL query is assembled, linted against the registered templates, and run. Results can be
  sorted (numbers, text, date-times). It can also query across archetype versions where a reviewed mapping exists, and,
  when an operator turns it on, start from a question in plain Japanese (an LLM; off by default, see below).
- **Path cards (semantic index).** Every node of a registered template becomes a searchable card; search by Japanese clinical
  words, with a reviewed alias table.
- **FHIR.** StructureDefinition profiles generated from each registered template (`/fhir/r5/StructureDefinition/:id`), and the
  openehr-rails CapabilityStatement. Records are read as FHIR Observation and Condition resources (`/openehr/fhir/Observation`,
  `/openehr/fhir/Condition`, searchable by `subject`); what the facade fills in itself is known limitation 24.
- **openEHR REST.** EHR, COMPOSITION (with its context and category) and AQL endpoints from openehr-rails (`/openehr/v1`), with a Postman collection in
  [`docs/demo/postman/`](docs/demo/postman/).

What it cannot do, and what to watch out for: [`docs/known-limitations.md`](docs/known-limitations.md) (in Japanese).
Above all, **there is no authentication or authorisation**.

Search and query evaluation results (questions, scores, known weaknesses, how to reproduce):
[`docs/evaluation-summary.md`](docs/evaluation-summary.md) (in Japanese). In short, as measured on main `4b25af4`
(2026-11-26): card search v1 Top-1 17/17, v2 10/13; AQL questions 12/12 for both the reference queries and the query
builder. The question sets are small; read the counts, not the percentages.

## Running it

### Development (Ruby 4.1.0)

Anlage runs on the exact Ruby in [`.ruby-version`](.ruby-version) (4.1.0; the `Dockerfile` stays on 4.0.10 until Docker Hub has `ruby:4.1.0-slim`).
The policy is the same as for the gems (`openehr`, `openehr-rails`): Ruby 3.3, 3.4, 4.0 and 4.1 are supported. For 3.3, 3.4
and 4.0, use the 2026-11-18 security releases (3.3.14, 3.4.13, 4.0.10) or later. Ruby 3.2 and earlier are not supported.

```sh
bundle install
bin/rails db:prepare
bin/rails server          # http://localhost:3000
bundle exec rspec         # tests (system specs need Chrome)
```

### Docker

The image uses the production settings (`RAILS_ENV=production`). It starts without `config/master.key` if you pass
`SECRET_KEY_BASE`. Data (SQLite) lives in `/rails/storage`; mount a volume there. Start it with Basic authentication:

```sh
docker build -t anlage .
docker run -d --name anlage -p 8080:80 \
  -e SECRET_KEY_BASE=$(openssl rand -hex 64) \
  -e ANLAGE_BASIC_AUTH_USERNAME=demo -e ANLAGE_BASIC_AUTH_PASSWORD='<a long password>' \
  -v anlage-storage:/rails/storage anlage
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8080/up        # 200 (no auth on /up)
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8080/patients  # 401
```

Load the sample data (5 fixture templates; 9 fictitious patients, 84 records). This **deletes all data and reloads it** (registered
definition bundles too, so the patient screen returns to the built-in one), so it must be enabled explicitly:

```sh
docker exec -e ANLAGE_ALLOW_DEMO_RESET=1 anlage bin/rails demo:reset
```

Open http://localhost:8080/ (user `demo` and your password). Sample OPTs are in [`spec/fixtures/opt/`](spec/fixtures/opt/)
(sources in [`docs/demo/opt-catalog.md`](docs/demo/opt-catalog.md)).

**Basic authentication** is applied to every screen and API only when **both** environment variables are set (setting just one
fails at boot). It is sent in clear text, so use it behind TLS. It is a minimal safeguard and does not make it acceptable to
enter real patient data. Without it, the openehr-rails engine (AQL console, FHIR, openEHR REST) returns 403 in production, but
**Anlage's own screens stay open to anyone** (known limitation 6b).

**Login through an identity provider (OpenID Connect)** is used only when `ANLAGE_OIDC_ISSUER`, `ANLAGE_OIDC_CLIENT_ID`,
`ANLAGE_OIDC_CLIENT_SECRET` and `ANLAGE_OIDC_REDIRECT_URI` are all set (setting some of them, or setting them together with
Basic authentication, fails at boot). Anlage stores no passwords: sign-in, two-factor authentication and account recovery are
the identity provider's. Register `https://<your host>/auth/openid_connect/callback` at the provider as the redirect URI and
pass the same value in `ANLAGE_OIDC_REDIRECT_URI`. A person who signs in for the first time has no role and sees nothing; an
administrator gives them one of three roles (view, record, administer) on the staff screen. Name the first administrators by
their subject identifier (`sub`) in `ANLAGE_OIDC_ADMIN_SUBJECTS` (comma separated). An idle session ends after
`ANLAGE_SESSION_TIMEOUT_MINUTES` (default 30). The APIs (`/openehr/v1`, FHIR) accept a signed-in browser session only; there is
no token authentication yet. A record saved while signed in keeps the staff member as its composer and as the committer of
each version (name and staff ID), and the record's version history shows the name. Plan: [`docs/design/oidc-login-plan.md`](docs/design/oidc-login-plan.md).

**Time zone.** Record times (event times and the composition's start time) are written with the UTC offset of the deployment's
time zone, and dates on the patient screen use the same zone. Set it with `ANLAGE_TIME_ZONE` (a Rails time zone name such as
`UTC` or `Europe/Berlin`; default `Asia/Tokyo`), for example `-e ANLAGE_TIME_ZONE=Europe/Berlin`. The zone in use is shown on
the patient screen. Records already saved keep the offset they were written with (known limitation 25). An example
environment file for `docker run --env-file` is in [`config/env.example`](config/env.example).

**Asking in plain language (LLM) is off by default.** The query builder can turn a Japanese question into a selection of items
and conditions with an LLM; Anlage then builds and checks the AQL itself. It calls an external API only when **all** of these are
set (a key alone does not turn it on), and every call costs money:

```sh
  -e ANLAGE_LLM=anthropic -e ANLAGE_LLM_MODEL='<model ID>' -e ANTHROPIC_API_KEY='<your key>' \
  -e ANLAGE_LLM_DAILY_CALL_LIMIT=100   # optional; calls per day (default 100)
```

The question text and the names of the candidate items are sent to the API; record contents are not. Anlage's screens have no
login of their own, so anyone who can reach an instance with this turned on can spend your API budget, up to the daily limit.
Which company receives the text is decided by `ANLAGE_LLM`: use `ANLAGE_LLM=openai` with `OPENAI_API_KEY` (instead of
`ANTHROPIC_API_KEY`) to call OpenAI, or `ANLAGE_LLM=local` (Ollama) or `ANLAGE_LLM=lmstudio` (LM Studio) to use a model server on the same machine (nothing is sent outside). Details: [`docs/nl-query.md`](docs/nl-query.md).

The user interface is in Japanese only (known limitation 5).

## Status

- Released: [v0.3.0](https://github.com/skoba/anlage/releases/tag/v0.3.0) (2026-11-29). Changes: [`CHANGELOG.md`](CHANGELOG.md).
  Acceptance script: [`docs/demo/acceptance-v0.3.0.md`](docs/demo/acceptance-v0.3.0.md) (in Japanese)
- Dependencies: openehr 2.9.0, openehr-rails 0.15.0, Ruby 4.0.10
- Good first issues: [label `good first issue`](https://github.com/skoba/anlage/labels/good%20first%20issue)
- Progress logs and design documents (in Japanese): [`docs/reports/`](docs/reports/), [`docs/design/`](docs/design/)

## License and community

Apache License 2.0 ([`LICENSE`](LICENSE)).

NPO openEHR Japan holds regular online meetings ([connpass](https://openehr-japan.connpass.com/)).
External issues and contributions are not yet formally accepted; this will be announced.
