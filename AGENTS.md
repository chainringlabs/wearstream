# WearStream

## Overview

WearStream is a self-hosted container that keeps a complete local copy of one person's raw
Whoop and Garmin Connect data. A supervisor runs each source on its own schedule, re-captures
a trailing window of recent days (vendors restate history and sync late), backfills history
to a configured start date, and writes every response as-is, with a sidecar, to an
append-only capture tree under `/data`. It has no UI and no listening port; the operator log
is the interface. Design: `docs/high-level-design.md`.

## Tech Stack

- Language: Python 3.15, the version the Chainguard runtime ships; `.python-version` pins the exact version CI and local shells use, and `requires-python` sets the minimum; managed with uv (one `pyproject.toml`, one `uv.lock`, no requirements files)
- HTTP: httpx (Whoop); `garminconnect` with its `curl_cffi` transport (Garmin Connect, consumer sign-in)
- Logging: structlog (console by default, JSON Lines with `WEARSTREAM_LOG_FORMAT=json`)
- Lint and format: Ruff; tests: pytest with coverage (at least 90%)
- Runtime: Chainguard distroless Python image, `tini` as PID 1, non-root, read-only root filesystem, `linux/amd64`
- CI: `chainringlabs/ci` shared workflows (supply chain, image build/sign/attest, GHCR retention) plus this repository's `test.yml`; Renovate with the `chainringlabs/renovate-config` preset
- Storage: local filesystem only (`/data`, `/state`, `/secrets`); no database

## Commands

*(The scaffold exists: the checks below and `wearstream version` run today; the other `wearstream` commands arrive with the components that own them.)*

- `uv sync --frozen` — install from the lock
- `uv lock --check` — the lock matches `pyproject.toml`
- `uv run ruff check --no-cache` and `uv run ruff format --check` — lint and format
- `uv run pytest` — run tests (with coverage)
- `uv run python scripts/check_specs.py` — every `@spec` cites an existing spec ID
- `uv run python scripts/check_sizes.py` — file and function size limits
- `wearstream daemon` — run the supervisor (the container entry point)
- `wearstream run <source> <job> [--day D]` — run one unit of work by hand
- `wearstream auth whoop|garmin` — interactive credential bootstrap
- `wearstream accept-schema <source> <collection>` — accept a payload shape change
- `wearstream status`, `wearstream config`, `wearstream healthcheck`, `wearstream version`

## Architecture

See the Components table in `docs/high-level-design.md`. Components (one design node each
under `docs/intent/`): capture, supervisor, checks, operator interface, whoop, garmin,
delivery. Sources depend on the core components, never the reverse.

## Environment Variables

Every setting is a `WEARSTREAM_` variable, listed with its default and bounds in
`docs/intent/operator/operator-design.md` and in `.env.example`. Only `WEARSTREAM_SOURCES` is
required. Credentials are files under `/secrets`, never environment values: a credential-like
variable stops startup. Never commit `.env`.

## LID
- Mode: Full
- Version: 1.4.7

## Linked-Intent Development (MANDATORY)

**Consult the `linked-intent-dev` skill for ALL code changes.** All changes flow through the arrow of intent in one direction:

```
HLD → LLDs → EARS → Tests → Code
```

- **All changes**: consult the `linked-intent-dev` skill if your harness provides it; otherwise read `docs/lid/workflow.md` before making changes, and if it is missing and `## LID` records no decline, offer the user once to add it from https://raw.githubusercontent.com/jszmajda/lid/v1.4.7/plugins/linked-intent-dev/skills/update-lid/references/workflow-doc.md (on decline, add `- Workflow doc: declined` to `## LID`). The workflow in one line: HLD check → LLD → EARS specs → edge audit → failing tests first → code — inspected at each phase.
- **Bug fixes**: walk the arrow like any other change — find where behavior diverged from intent and cascade from there. No short-circuit.

Each phase's output is inspected — by the user or an inspector they name — before the next begins; ambiguous spec readings go back to the user. **Docs carry current intent, written to be read cold** — write each doc as if authored fresh today, from current intent alone: no narration of how it changed, no meaning that needs the conversation that produced it, no rebuttals to questions only a past discussion raised. Rationale, considered alternatives, and constraints a fresh author would independently write stay; record rejected alternatives and why in the LLD's Decisions & Alternatives table, not as asides in body prose.

**Memory vs. intent.** Before saving durable project knowledge to agent or tool memory, test whether it is project *intent* — would a fresh agent, in any tool, next session, need it to build this system correctly? If yes, record it in the arrow (HLD / LLD / EARS / decision doc), which travels and cascades — not in private, per-tool memory, where intent escapes the arrow. Knowledge about the user or how they like to work stays in memory.

### Navigation

| What you need | Where to look |
|---|---|
| High-level design | `docs/high-level-design.md` |
| Design tree (sub-HLDs, LLDs, their specs) | `docs/intent/` — one folder per node |
| EARS specs | beside each design doc as `{node}-specs.md` in the node's folder under `docs/intent/` |
| Decision docs | `docs/decisions/` (project-level) and `docs/intent/<segment>/decisions/` |

### Terminology

- **HLD**: High-Level Design — single project-level doc at `docs/high-level-design.md`.
- **LLD**: Low-Level Design — detailed component design doc in `docs/intent/`. The design layer is a recursive tree: the root is the HLD, leaf LLDs own EARS, and a component deep enough to outgrow one doc becomes a sub-HLD (HLD-shaped, owns no EARS) with children beneath it. "HLD" and "LLD" are roles by position; depth-2 (one HLD over flat leaf LLDs) is the default.
- **EARS**: Easy Approach to Requirements Syntax — structured one-line requirements beside each design doc as `{node}-specs.md` in the node's folder under `docs/intent/`. IDs are path-concatenated — the root-to-leaf path of the owning segment plus a number — so a prefix grep gathers a subtree. Markers: `[x]` implemented, `[ ]` active gap, `[D]` deferred.
- **Arrow**: the unidirectional chain from vision to code (HLD → LLDs → EARS → Tests → Code). Strictly a DAG of intent.
- **Arrow segment**: the territory owned by one leaf LLD — the LLD itself plus the specs, tests, and code that cite its EARS IDs. The boundary is the leaf prefix. Within-segment cascade is free; across-segment cascade pauses.
- **Cascade**: propagating a change downstream through the arrow so adjacent levels stay coherent.

### Code annotations

Annotate code and tests with `@spec` comments citing EARS IDs:

```
# @spec SUPERVISOR-CHILD-001
```

Place the annotation at the *entry point of the behavior's implementation graph* — the topmost function or module owning the specified behavior, not every helper. When a behavior spans multiple subsystems (UI + API + database, for example), annotate at the entry point in each subsystem. Tests follow the same rule: annotate the test that directly exercises the spec, not every inner assertion.
