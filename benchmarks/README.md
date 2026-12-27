# Benchmarks — does Agentic Perl make an AI agent better at Perl?

The hypothesis in the repository README is empirical: *contemporary LLMs may
generate and maintain constrained Perl more efficiently than unconstrained
code.* This directory is the experiment that can falsify it.

One coding agent (Pi), one set of acceptance tests, three task types, three
conditions. Everything the agent sees and everything it produces is recorded as
JSON lines so a result can be recomputed and audited later.

## Design

### Tasks (what the agent is asked to do)

| Task | Type | Starter state |
| --- | --- | --- |
| `01-from-zero` | write new code | empty workspace, only the spec |
| `02-modify-existing` | extend working code | working `jobq`, passing tests, new requirements |
| `03-troubleshoot` | diagnose and repair | `jobq` with injected defects and a failing test suite |

All three tasks build the same program (`jobq`, a file-backed job queue with
atomic writes, id validation and JSON output), so the acceptance tests are
comparable across tasks and the only variable is the *kind* of work.

The acceptance suite of each task lives in this repository and is **not** in
the agent's workspace: the agent works from `spec.md`, the grader runs
`acceptance.t` afterwards.

### Conditions (what the agent is given)

| Condition | Skill loaded | `use Agentic::Strict` | Policy file | Modules vendored |
| --- | --- | --- | --- | --- |
| `baseline` | none | no | no | no |
| `conventions` | `perl-strict-conventions` | recommended by the skill | no | no |
| `agentic` | `agentic-perl` (+ conventions) | required by the policy | `policies/jobq.json` | `lib/Agentic/*.pm` |

The conditions differ only in the prompt preamble, the skill, and the files
present in the workspace. The task specification is byte-identical.

`agentic` adds:

* `lib/Agentic/{Strict,Contract,Capability,Architecture}.pm`
* `policies/jobq.json` — static contract (banned constructs, required pragma,
  subroutine size/complexity/nesting limits, file length, forbidden modules)
* `WHY.md` / `HOW.md` starting points
* `bin/agentic-perl-lint` and `bin/agentic-check`

### Metrics (what is recorded)

| Metric | Source | Why |
| --- | --- | --- |
| `tokens.input`, `tokens.output`, `tokens.cache_read` | Pi JSON event stream, `message_end` usage | inference cost |
| `cost_usd` | same | money |
| `turns`, `tool_calls` | `turn_end`, `tool_execution_start` events | correction cycles |
| `wall_seconds` | harness clock | time to done |
| `acceptance.passed`, `acceptance.not_ok` | hidden acceptance suite | functional correctness |
| `policy.violations` | `agentic-perl-lint --json` (condition `agentic` only) | architectural violations |
| `source.files`, `source.lines`, `source.deps` | workspace scan after the run | code size, dependencies |
| `exit_code`, `timed_out` | harness | aborted runs |

Not yet automated (the two measurements the original proposal called most
important):

* **regression rate over 20 successive feature requests** — the natural
  extension is a `04-evolution` task that replays a fixed list of 20 feature
  prompts and re-runs the acceptance suite after each. The harness already
  records acceptance per run, so the task is a loop around `run_trial`.
* **maintenance by a smaller local model** — run the same matrix with
  `--model` pointing at a local model (for example `flexllama/Qwen3.5-9B`) and
  compare the acceptance rate of the two conditions.

## Running it

```sh
# one trial: task, condition, 3 runs, a specific model
benchmarks/harness/bench.pl \
    --task 01-from-zero \
    --condition agentic \
    --runs 3 \
    --model openrouter/anthropic/claude-sonnet-latest \
    --out benchmarks/results/run-claude-sonnet.jsonl

# the whole matrix (3 tasks x 3 conditions x 3 runs)
benchmarks/harness/bench.pl --runs 3 --model <provider/model>

# accept both a custom task and both conditions 3 times
benchmarks/harness/bench.pl --task 03-troubleshoot --condition baseline --condition agentic --runs 5

# dry run: no model, copy a reference solution into the workspace instead
benchmarks/harness/bench.pl --task 02-modify-existing --condition agentic \
    --fixture benchmarks/tasks/02-modify-existing/solutions/perl-agentic
```

Options: `--timeout` (per agent run, default 900 s), `--work` (workspace root,
default `benchmarks/work`), `--keep` (keep workspaces for inspection),
`--out` (JSONL file).

Requirements: `pi` on `PATH`, a configured model (or `--model`), the Perl
modules used by the tasks (`JSON::PP`, `Test2::V0`, `PPI`, `Type::Tiny`,
`Types::Standard`).

## Reference solutions

Each task ships reference solutions used to validate the acceptance suite and
the grader:

```
benchmarks/tasks/01-from-zero/solutions/perl-plain/      one file, plain Perl
benchmarks/tasks/01-from-zero/solutions/perl-agentic/    Agentic Perl, module split, policy
benchmarks/tasks/02-modify-existing/solutions/...
benchmarks/tasks/03-troubleshoot/solutions/...
```

`benchmarks/results/reference-solutions.jsonl` is the recorded result of
running the harness with `--fixture` for each combination. It proves the
grader works (every reference solution passes its acceptance suite; the agentic
ones score zero policy violations) and gives a size baseline: how many lines and
dependencies each solution needs. It is **not** an agent measurement — the token
and turn fields are zero by construction.

## Honest reporting rules

1. Report a condition's result as `passed / runs`, never as a single run.
2. A timed-out run counts as failed, not excluded.
3. `policy.violations > 0` in the `agentic` condition means the agent produced
   code its own contract rejects — report it next to the acceptance result, not
   instead of it.
4. Do not tune `policies/jobq.json` after seeing results. If the policy changes,
   rerun every condition.
5. Keep the acceptance suite hidden from the agent. If a task spec and an
   acceptance test disagree, fix the spec.

## Threats to validity

* Small sample sizes. One run of a task is an anecdote; the harness defaults to
  one run to keep accidental single-run conclusions out of the results, use
  `--runs`.
* The `agentic` condition starts with more files, so the agent reads more
  context before writing anything. That cost is part of the measurement.
* A model that has memorised Perl idioms may do well in `baseline` on the small
  tasks; use the evolution task before generalising.
* The tasks are small. A negating result here only says something about
  small, self-contained tooling programs.

## Directory layout

```
benchmarks/
├── README.md                  this file
├── harness/
│   ├── bench.pl               the runner (records one JSON line per trial)
│   ├── prompts/               condition preambles: baseline, conventions, agentic
│   └── policies/jobq.json     the policy shipped to the agentic condition
├── tasks/
│   ├── lib/Bench/Acceptance.pm  subprocess helper shared by the graders
│   ├── 01-from-zero/{spec.md,acceptance.t,solutions/}
│   ├── 02-modify-existing/{spec.md,starter/,acceptance.t,solutions/}
│   └── 03-troubleshoot/{spec.md,starter/,acceptance.t,solutions/}
├── results/
│   ├── README.md               how to read the JSONL files
│   └── reference-solutions.jsonl
└── work/                       throwaway workspaces (git-ignored)
```
