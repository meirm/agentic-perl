# Results

Every trial is one JSON object per line (JSONL). Files here are records of
actual runs; the harness writes them, humans do not edit them.

## Files

| File | What it is |
| --- | --- |
| `reference-solutions.jsonl` | harness dry runs (`--fixture`) of the reference solutions: proves the grader works and records the size of each solution. Tokens/turns are zero; these are **not** agent measurements. |
| `pilot-free-model.jsonl` | the first two real agent runs, with a small free hosted model: `01-from-zero` under `baseline` and `agentic`. |

## Record format

```json
{
  "timestamp": "Sun Dec 27 12:00:00 2026Z",
  "task": "01-from-zero",
  "condition": "agentic",
  "run": 1,
  "model": "openrouter/anthropic/claude-sonnet-latest",
  "fixture": null,
  "wall_seconds": "412.7",
  "exit_code": 0,
  "timed_out": false,
  "tokens": { "input": 184320, "output": 9120, "cache_read": 0, "cache_write": 0, "total": 193440 },
  "cost_usd": "0.9120",
  "turns": 27,
  "tool_calls": 61,
  "stream_errors": 0,
  "aborted": false,
  "acceptance": { "passed": true, "exit": 0, "ok": 44, "not_ok": 0, "output": "..." },
  "policy": { "violations": 0, "output": "..." },
  "source": { "files": 3, "lines": 161, "deps": 8 },
  "stream_bytes": 512344
}
```

Field notes:

* `tokens` are summed from `message_end` events of assistant messages in Pi's
  JSON stream, so they are provider-reported numbers, not estimates.
  `tokens.cache_read` can dwarf `input` on providers that cache prompts; report
  both.
* `acceptance.ok` / `acceptance.not_ok` count individual TAP assertions, not
  subtests; `acceptance.exit` is `prove`'s exit status.
* `policy.violations` is `null` outside the `agentic` condition (no policy is
  present). `-1` means the lint run itself failed.
* `source` counts files, lines and distinct non-pragma `use` modules in the
  candidate workspace, excluding the vendored `lib/Agentic` modules and the
  harness tools.
* `stream_errors` counts provider-stream error events; `aborted` is set when Pi
  ended with `agent_settled.aborted`. Both were added after the first pilot
  runs, so the two records in `pilot-free-model.jsonl` do not have them.
* The raw event stream of each real run is written to `<results-file>.streams/`
  so a surprising number can be traced back to the transcript.

## Reference solutions

`reference-solutions.jsonl` was produced with:

```sh
out=benchmarks/results/reference-solutions.jsonl
for t in 01-from-zero 02-modify-existing 03-troubleshoot; do
    for c in baseline conventions; do
        benchmarks/harness/bench.pl --task $t --condition $c \
            --fixture benchmarks/tasks/$t/solutions/perl-plain --out $out
    done
    benchmarks/harness/bench.pl --task $t --condition agentic \
        --fixture benchmarks/tasks/$t/solutions/perl-agentic --out $out
done
```

Result: all nine runs pass their acceptance suite, and the three `agentic` runs
report zero policy violations. Size of the reference solutions:

| Task | Plain Perl | Agentic Perl |
| --- | --- | --- |
| `01-from-zero` | 1 file, 122 lines, 3 deps | 3 files, 161 lines, 8 deps |
| `02-modify-existing` | 2 files, 193 lines, 4 deps | 4 files, 258 lines, 10 deps |
| `03-troubleshoot` | 2 files, 171 lines, 4 deps | 4 files, 204 lines, 10 deps |

Read that table honestly: the Agentic Perl solutions are **larger** than the
plain ones. Contracts, capabilities and modules cost lines. The hypothesis under
test is not "Agentic Perl is shorter" but "an agent writing Agentic Perl needs
fewer correction cycles, produces fewer defects and fewer contract violations".
Source length is a reported metric, not a goal.

## Pilot: one free model, one task, two conditions

`pilot-free-model.jsonl` records two real runs of `01-from-zero` with
`openrouter/~recursive/flint-latest:free`, one run each:

| Condition | Acceptance | TAP assertions | Turns | Output tokens | Wall | Source |
| --- | --- | --- | --- | --- | --- | --- |
| `baseline` | fail | 42 ok / 6 not ok | 13 | 12 973 | 500 s | 222 lines |
| `agentic` | fail | 0 ok | 5 | 226 | 247 s | no deliverable |

What happened:

* **baseline** implemented most of the spec and failed on one clause: the id
  rule that `..` is not allowed (`dot..dot` was accepted and written as a file).
  A concrete, diagnosable defect — exactly the kind of thing a contract or a
  test would catch earlier.
* **agentic** produced no deliverable. Re-running the same Pi invocation by hand
  with the same model returns `Request was aborted`, so the provider rejected
  the request once the two skill files and the condition preamble were added to
  the context. That is a property of that free model, not of Agentic Perl, and
  it is a result in itself: the guard rails add roughly 6-8k tokens of
  instruction context before any work starts.

Conclusion from the pilot: the harness works end to end (stream parsing, token
accounting, hidden acceptance, policy lint, source measurement) and the
comparison needs a model that can hold the extra context. Use a capable model
and `--runs 3` or more before drawing any conclusion about the hypothesis.

## Honest reporting rules

1. Report a condition as `passed / runs`, never as a single run.
2. A timed-out or provider-aborted run counts as failed, not excluded.
3. `policy.violations > 0` in the `agentic` condition means the agent produced
   code its own contract rejects — report it next to the acceptance result, not
   instead of it.
4. Do not tune `policies/jobq.json` after seeing results. If the policy changes,
   rerun every condition.
5. Keep the acceptance suite hidden from the agent. If a spec and an acceptance
   test disagree, fix the spec (one such disagreement was found and fixed: a
   one-second clock tolerance in the `stats` age assertion).
