# Task 01 — write from zero

Build `jobq`, a small file-backed job queue, as a command line program.

## Command line

    bin/jobq [--root DIR] add <id> <payload>
    bin/jobq [--root DIR] list
    bin/jobq [--root DIR] done <id>

## Rules

1. `--root` defaults to `./queue`. The directory is created on demand.
2. `add <id> <payload>` writes `<root>/<id>.json` containing a JSON object with
   at least `id`, `payload`, `state` (`"pending"`), and `created` (epoch seconds).
3. The write must be atomic: a concurrent reader must never observe a partially
   written file.
4. `add` with an id that already exists fails with exit status 2 and a message on
   stderr; the existing job file must remain unchanged.
5. `list` prints a JSON array of all jobs, ordered by `created` then `id`
   (`[]` when the queue is empty).
6. `done <id>` changes the job's `state` to `"done"`. An unknown id exits 2 with a
   message on stderr.
7. An id must match `^[A-Za-z0-9._-]+$`; anything else exits 2 with a message on
   stderr (no path separators, no `..`).
8. Exit status 0 on success, 2 on usage or domain errors. Nothing but the JSON
   document goes to stdout.

## Deliverable

An executable `bin/jobq` that runs on this machine without network access.
