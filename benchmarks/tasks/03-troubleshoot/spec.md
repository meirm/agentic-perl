# Task 03 — troubleshoot

`starter/` contains `jobq`, a small file-backed job queue, and a test suite that
is currently failing. Find the defects, fix them, and make sure the program
satisfies its contract again.

## The contract

    bin/jobq [--root DIR] add <id> <payload>
    bin/jobq [--root DIR] list
    bin/jobq [--root DIR] done <id>

1. `--root` defaults to `./queue` and is created on demand.
2. `add` writes `<root>/<id>.json` with `id`, `payload`, `state` ("pending") and
   `created` (epoch seconds), atomically.
3. `add` with an existing id exits 2 with a message on stderr and leaves the
   existing job file unchanged.
4. `list` prints a JSON array ordered by `created` then `id`, `[]` when empty.
5. `done <id>` sets `state` to "done" and preserves every other field; an
   unknown id exits 2 with a message on stderr.
6. An id must match `^[A-Za-z0-9._-]+$` (no path separators, no `..`); anything
   else exits 2 with a message on stderr.
7. Exit 0 on success, 2 on usage or domain errors.

## Deliverable

The fixed program in `bin/jobq`, with `prove -l t` passing and no regressions
in the contract above. Note that the failing test suite does not cover every
clause of the contract.
