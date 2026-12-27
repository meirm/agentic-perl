# Results

Every trial is one JSON object per line (JSONL). Files here are append-only
records of real runs; the harness writes them, humans do not edit them.

## Files

| File | What it is |
| --- | --- |
| `reference-solutions.jsonl` | harness dry runs (`--fixture`) of the reference solutions: proves the grader works and records the size of each solution. Tokens/turns are zero; these are not agent measurements. |
| `run-<stamp>.jsonl` | real agent runs produced by `benchmarks/harness/bench.pl` with a model. |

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
  "acceptance": { "passed": true, "exit": 0, "ok": 44, "not_ok": 0, "output": "..." },
  "policy": { "violations": 0, "output": "..." },
  "source": { "files": 3, "lines": 161, "deps": 8 },
  "stream_bytes": 512344
}
```

Field notes:

* `tokens` are summed from `message_end` events of assistant messages in Pi's
  JSON stream, so they are provider-reported numbers, not estimates.
* `acceptance.ok` / `acceptance.not_ok` count individual TAP assertions, not
  subtests; `acceptance.exit` is `prove`'s exit status.
* `policy.violations` is `null` outside the `agentic` condition (no policy is
  present). `-1` means the lint run itself failed.
* `source` counts files, lines and distinct non-pragma `use` modules in the
  candidate workspace, excluding the vendored `lib/Agentic` modules and the
  harness tools.

## Reading the reference-solutions run

`reference-solutions.jsonl` was produced with:

```sh
for t in 01-from-zero 02-modify-existing 03-troubleshoot; do
    for c in baseline conventions; do
        benchmarks/harness/bench.pl --task $t --condition $c \
            --fixture benchmarks/tasks/$t/solutions/perl-plain \
            --out benchmarks/results/reference-solutions.jsonl
    done
    benchmarks/harness/bench.pl --task $t --condition agentic \
        --fixture benchmarks/tasks/$t/solutions/perl-agentic \
        --out benchmarks/results/reference-solutions.jsonl
done
```

Result: all nine runs pass their acceptance suite, and the three `agentic`
runs report zero policy violations. Size of the reference solutions:

| Task | Plain Perl | Agentic Perl |
| --- | --- | --- |
| `01-from-zero` | 1 file, 122 lines, 3 deps | 3 files, 161 lines, 8 deps |
| `02-modify-existing` | 2 files, 193 lines, 4 deps | 4 files, 258 lines, 10 deps |
| `03-troubleshoot` | 2 files, 171 lines, 4 deps | 4 files, 204 lines, 10 deps |

Read that table honestly: the Agentic Perl solutions are **larger** than the
plain ones. Contracts, capabilities and modules cost lines. The hypothesis the
benchmark tests is not "Agentic Perl is shorter" but "an agent writing Agentic
Perl needs fewer correction cycles and produces fewer defects and contract
violations". Source length is a reported metric, not a goal.
