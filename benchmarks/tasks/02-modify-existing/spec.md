# Task 02 — modify existing code

`starter/` contains a working `jobq` (see `spec` of task 01 for the original
contract) and a passing test suite. Extend it without breaking anything.

## New requirements

1. New subcommand `jobq [--root DIR] stats` prints a JSON object:

       {"total":N,"pending":N,"done":N,"oldest_pending_age_seconds":N}

   * when there is no pending job, `oldest_pending_age_seconds` is `null`
     (JSON `null`, not `0`, not `-1`, not missing).
   * when the queue is empty: `{"total":0,"pending":0,"done":0,"oldest_pending_age_seconds":null}`.
2. `jobq [--root DIR] list --state pending` and `list --state done` filter the
   output. An unknown `--state` value is a usage error (exit 2, message on
   stderr). `list` without `--state` keeps returning all jobs.
3. All existing behaviour must keep working: atomic writes, duplicate-id
   rejection, id validation, created-then-id ordering, exit codes.
4. The existing test suite under `t/` must still pass, and the new behaviour
   must be covered by tests you add.

## Out of scope

- Deleting jobs, priorities, retries, multiple queues.
