---
name: agentic-perl-adoption
description: Evaluate a Perl repository for Agentic Perl adoption and onboard it wave by wave — probe it with agentic-evaluate, set up the test runner and the policy gate, cut complexity before moving code, move subroutines into Rsnapshot-style modules under Rsnapshot::State, and ratchet the policy. Use when asked "should we use agentic-perl on this repo", "evaluate this repo with agentic-perl", "onboard a repo to agentic perl", "split this long Perl file", or "bring this legacy Perl repo up to date".
---

# Agentic Perl adoption: evaluate a repo, then onboard it in waves

Two jobs in one skill:

1. **Evaluate** — decide in minutes whether a repository is a candidate, how far
   it is from the profile, and which wave to start with.
2. **Onboard** — do the work in reversible waves, each one ending with a green
   gate (`dev/agentic-gate`) and a commit.

The worked example is rsnapshot (7,853-line single script → 4.1k script + 25
modules) — see `docs/case-study-rsnapshot.md` in the agentic-perl repo.

## When to use

- "Should we adopt agentic-perl on <repo>?" / "evaluate this repo".
- "Bring <legacy Perl repo> up to date", "split this 7k-line script".
- The repo has no policy yet, or has one that fails on day one.

Not for writing new code inside a repo that already has a policy — use the
`agentic-perl` skill for that.

## Part 1 — Evaluate a candidate (15 minutes)

```sh
perl -I<agentic-perl>/lib <agentic-perl>/bin/agentic-evaluate --json <repo-dir>
```

It reports: files, lines, subroutines, construct violations by rule, the
subroutines over 60 lines, the files over 600 lines, the number of modules the
code needs at the 300-line limit, and a verdict:

| Verdict | Meaning | First wave |
| --- | --- | --- |
| `blocked: construct bans fail today` | the code uses `system`/backticks/etc. | wave 1: gate with a ratchet that passes, then remove the banned constructs |
| `not a candidate: too small to matter` | under ~3 files / 300 sub-lines | just use `agentic-perl` directly |
| `candidate: bans already pass; size work remains` | no banned constructs, big files | wave 2: complexity, then module split |
| `candidate: already close to the profile` | small and clean | adopt `strict.json` as-is |

Then answer three questions in the report:

1. **Is there a test suite?** No suite → build the safety net first (wave 0),
   before touching any code. For autotools-less environments, a runner that
   does the same substitutions as `./configure` is ~60 lines (see
   `dev/run-tests.sh` in the rsnapshot case study).
2. **What is the module shape?** `modules_needed = sub_lines / 300`. Say the
   number out loud: 6,000 lines of subs means ~20 modules, not 3.
3. **Where is the state?** Count file-scope globals and references to them
   (`grep -c 'config_vars' file`). That number decides whether modules can be
   pure functions or need a state object threaded through.

Do **not** start by moving the biggest subroutine. A 1,000-line subroutine
moved is still a 1,000-line subroutine: complexity first, then lines.

## Part 2 — Onboard in waves

Each wave: policy ratchet + code change + tests green + commit. Never two waves
in one commit.

### Wave 0 — gate green before anything else

```sh
cp -r <agentic-perl>/lib/Agentic lib/Agentic          # vendored modules
mkdir -p policies dev
cp <agentic-perl>/bin/agentic-perl-lint <agentic-perl>/bin/agentic-check dev/
```

Write `policies/<repo>.json` from `policies/default.json` but **turn every rule
off that the code violates today** and write the reason in `description`. The
gate must be green on the first commit; a policy that fails on day one teaches
everyone to bypass it.

Two policies from the start:

| Policy | Scope | Limits |
| --- | --- | --- |
| `<repo>.json` | the monolith / existing scripts | construct bans only; `max_file_lines` set to today's size (the ratchet) |
| `<repo>-lib.json` | new modules | strict: 30-line subs, cc 8, nesting 3, 300-line files |

Keep a third `<repo>-legacy.json` for modules moved out of the monolith that
still carry legacy-shaped functions: same bans and `Agentic::Strict`, looser
size limits. Files move from legacy → lib as they are tidied. `dev/agentic-gate`
runs all three plus the tests.

### Wave 1 — one audited place for process execution

Every `system`/backticks/`qx`/pipe-open goes through one module
(`Rsnapshot::Command`): `run($prog, \@args)` (no shell), `shell($line)` (only
for config directives documented as shell command lines), `capture`.
`Agentic::Strict` forbids the rest by policy, and the single module is the only
file excluded from the strict policy. This is what closes the quoting class of
bugs (spaces in paths, newlines in filenames).

### Wave 2 — complexity before lines

Fix cyclomatic complexity and nesting **in the monolith** before moving code:

| Pattern | Extraction |
| --- | --- |
| `if ($name eq 'x') { ... }` chain | dispatch table `%HANDLER` + one small sub per branch |
| long sequence of phases in one sub | one helper per phase (`_rotate_oldest`, `_validate_required_directives`) |
| `if (0 == $test) { my $r = op(); if (0 == $r) { bail(...) } }` repeated | `_move_or_bail` / `_remove_or_bail` / `_copy_or_bail` |
| `if (($verbose > 4) or ($loglevel > 4)) { if ... print_cmd ... elsif ... log_msg }` | `_trace_call($state, "...")` |

Verify with the linter after every extraction: `cc>15: 0, nest>4: 0` is the
exit condition for this wave.

### Wave 3 — module split, one family at a time

Order that works:

1. **Documentation out** (`docs/<name>.pod`) — zero risk, thousands of lines.
2. **State object** (`Rsnapshot::State`): holds the parsed config hash plus
   *references* to the flags the monolith still owns. References, not copies —
   then no `$verbose = 3` in the monolith has to change.
3. **Leaf modules** (log, display, exit/bail) — everything else calls them, so
   they go first even though they are small.
4. **Config parser** (directive handlers as tables), then **lock/diff/upgrade**.
5. **Rotate/interval**, then **backup/copy**, then **CLI**. The monolith keeps
   the bootstrap, the state object and the main flow (~400 lines).

The per-subroutine pattern:

```perl
# before, in the monolith
sub rotate_lowest_middle {
    my ($interval, $interval_max) = @_;
    if (-d "$config_vars{'snapshot_root'}/$interval.$i") { ... print_msg(...) }
}

# after, in lib/Rsnapshot/Rotate.pm
sub rotate_lowest_middle {
    my $state = shift(@_);
    my ( $interval, $interval_max ) = @_;
    my $config = $state->config;                    # was %config_vars
    ... $config->{'snapshot_root'} ... Rsnapshot::Log::print_msg($state, ...)
}
```

## Tooling rules for the rewrite itself

- **Never regex-rewrite over string literals.** Replacing `foo(` with
  `Pkg::foo( $state, ` over a whole file also rewrites error messages
  (`"Warning! sync_cp_src_dest(...)"`). Use a token-aware pass: `dev/code-spans`
  prints the byte ranges of every string/comment/POD token, and the rewrite
  skips matches that start inside one.
- **Verify the tree is tracked.** `git ls-files | grep lib/` after the first
  module commit. A `.gitignore` entry like `rsnapshot` (unanchored, for a built
  binary) also ignores a `lib/Rsnapshot/` directory on a case-insensitive
  filesystem — the commits then contain the call sites but none of the modules.
  Fix the pattern with a leading slash (`/rsnapshot`) and re-commit.
- **Recompute spans after each replacement**, and apply edits from the end of
  the file backwards so earlier offsets stay valid.
- **One module per commit**, `perl -c` + full suite in between. Revert at the
  first sign of string damage rather than patching over it.

## Gate checks worth adding while you work

`dev/check-structure` (copied from `<agentic-perl>/dev/`, a ~90-line PPI script) catches the accidents that the
tests and the linter miss:

| Check | Accident it catches |
| --- | --- |
| no `sub` nested inside another `sub` | a text splice swallowed one closing brace; the helper still runs, the metrics lie |
| no file-scope `my @x = (...)` / `my %x = (...)` after the program flow | the table is initialised after the main program has already exited: empty table, silent no-op |
| every `Pkg::name(...)` call has a `sub`/`fun` in that module | a deleted subroutine that only fails on an untested path |

## Pitfalls that cost real time

- **A `fun` contributes/consumes the class name.** `Rsnapshot::State->new($hash)`
  passes two arguments; declare `args => [ Str, HashRef ]` for constructors
  called as methods.
- **Contract argument types are checked, not coerced.** `Optional[T]` accepts a
  missing key and an explicit `undef`; `Maybe[T]` is the same thing in
  Type::Tiny; `Optional[Int]` in old Type::Tiny generations rejects `undef`
  unless you check `display_name` (contracts in this repo handle it).
- **Signatures need the feature.** `sub f ($x) {...}` without `use
  Agentic::Strict` (or `use v5.34`) is a prototype: `$x` stays undef and the
  function silently returns nothing.
- **`use lib` before `use Agentic::Strict`** — `use` is compile-time and ordered.
- **A moved subroutine needs `$state` prepended at every call site**, including
  calls from the same module (same package, still needs the argument), and
  including calls inside `eval`, `map`, and closures.
- **Closures in module-level tables** capture nothing: if a table entry needs
  `$state`, pass it in as the first argument at call time.
- **A test suite that passes is not proof.** rsnapshot's suite stayed green with
  `copy_symlink` deleted because no test copied a symlink (the native path is
  only taken when `cmd_cp` is *not* configured). When you fix a hole, add the
  test that would have failed, and check it fails when you remove the fix.

## Reporting

For an evaluation, report: verdict, files/lines/subroutines, violations by
rule, subs over 60 lines (top 15), files over 600 lines, `modules_needed`, and
whether a test suite exists. For a wave, report: policy change (the ratchet
number), lines moved, test count before/after, and gate result.

## Verification

```sh
<agentic-perl>/bin/agentic-evaluate --json <repo>    # verdict + numbers
dev/agentic-gate                                     # policy x3 + structure + suite
git ls-files | grep '^lib/'                          # the modules are actually tracked
```

## See also

`skills/agentic-perl/SKILL.md` (writing code under the profile),
`skills/perl-strict-conventions/SKILL.md` (rules without tooling),
`policies/README.md` (rule reference),
`docs/case-study-rsnapshot.md` (the worked example, all waves),
`dev/code-spans`, `dev/check-structure` (copy them into the repo you are
onboarding: `cp <agentic-perl>/dev/{code-spans,check-structure} dev/`).
