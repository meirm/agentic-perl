# Case study: bringing rsnapshot under the Agentic Perl profile

[rsnapshot](https://github.com/rsnapshot/rsnapshot) is a widely used filesystem
snapshot utility: 7,853 lines in one Perl script (`rsnapshot-program.pl`) plus
four helper scripts, a 17-file `t/` regression suite, 43 open issues and 12
open PRs. It is exactly the shape of code the Agentic Perl argument is about —
valuable, stable, text-and-process heavy Perl that no one wants to rewrite, and
that is hard to change safely.

This is the record of the first three waves of bringing it under the profile.
The work lives on the `agentic-perl` branch of a local clone
(`~/git/riunx/public/rsnapshot`); every number below is reproducible with
`dev/agentic-gate` and the measurement command in the last section.

## Safety net first

The repository builds with autotools (`autogen.sh`, `configure`, `make test`).
`automake` is not installed on the development machine, so the first commit is
`dev/run-tests.sh`: the same `@VAR@` substitutions as `autogen.sh` +
`configure`, then `Test::Harness` over `t/*/*.t`. It runs the whole suite in
about 4 seconds:

```
Files=17, Tests=63, 4 wallclock secs
Result: PASS
```

Without that, nothing below would be honest.

## The gate and the ratchet

`dev/agentic-gate` runs two policy passes and the regression suite:

| Pass | Policy | Scope |
| --- | --- | --- |
| scripts | `policies/rsnapshot.json` | `rsnapshot-program.pl`, `rsnapshot-diff.pl` |
| library | `policies/rsnapshot-lib.json` | `lib/Rsnapshot/**` (new modules) |
| tests | `dev/run-tests.sh` | `t/*/*.t` |

The ratchet rule: a policy may only enforce what the code already satisfies.
Wave 0 turned on every rule the scripts already passed and left `system_exec`
and `backtick` off with a written reason. Wave 1 removed the violations and the
same commit flipped both rules to `1`. From then on, a new `system(` call in
the monolith fails the gate.

New modules are held to the strict profile from the start: `Agentic::Strict`
required, all construct bans, `Agentic::Contract` on entry points, subroutines
under 30 lines, files under 300 lines.

## What changed

| | master | `agentic-perl` branch |
| --- | --- | --- |
| `rsnapshot-program.pl` | 7,853 lines | 7,386 lines |
| Policy violations under the full strict rules | 68 | 55 |
| `system()` call sites in the script | 13 | 0 |
| Construct-ban violations in the script | 13 | 0 |
| New modules | — | 4 files, 673 lines |
| Regression tests | 17 files / 63 subtests | 18 files / 72 subtests |
| `parse_config_file` | 1,016 lines, complexity 199 | 844 lines, complexity 159 |

### Wave 0 — gate green (`2e84b66`)

Vendored `lib/Agentic/*`, wrote both policies, added `dev/agentic-gate`. The
only code change needed to make the first pass green was `use warnings;` in
`rsnapshot-diff.pl`, which had relied on the `-w` shebang switch.

### Wave 1 — process execution in one module (`fee4831`)

The 13 `system()` call sites became `Rsnapshot::Command::run()` and
`Rsnapshot::Command::shell()`:

* `run($program, \@args, \%opts)` forks and execs with an argument list. No
  shell, so no word splitting and no quoting to get wrong. Every command built
  from config values uses it: rsync via rsnapshot-diff, `cp -al`, `rm -rf`, du,
  logger, lvcreate/lvremove/mount/umount.
* `shell($command_line, \%opts)` runs `/bin/sh -c` and exists only for the
  directives the documentation defines as shell command lines: `cmd_preexec`,
  `cmd_postexec`, and `backup_script` entries, which may carry arguments.
* The LVM snapshot create/delete sites used `system(join " ", @cmd_stack,
  ">/dev/null")` only to append a redirect. They now call `run()` with
  `stdout_null => 1`, which removes the shell from the LVM path as well.

Both return the raw wait status like `system()`, so `get_retval()` and the
existing `!= 0` checks are untouched.

This is the wave that matters for the backlog: `#327` (rsync_long_args quotes
not preserved), `#345` (filename with newline), `#165` (backup dir with
spaces), `#350` (`cp -al` failure) are all the shell-string class, and the
policy now makes a new instance of that class a build failure.

### Wave 2 — pure predicates and path helpers (`02835c6`)

21 subroutines that touch nothing but their arguments left the monolith, split
by concern:

* `Rsnapshot::Value` (134 lines) — `is_valid_loglevel`,
  `is_valid_rsync_numtries`, `is_integer`, `is_boolean`, `is_comment`,
  `is_blank`, `is_valid_rsync_short_args`.
* `Rsnapshot::Path` (287 lines) — `is_ssh_path`, `is_cwrsync_path`,
  `is_anon_rsync_path`, `is_linux_lvm_path`, `is_real_local_abs_path`,
  `is_valid_local_abs_path`, `is_valid_local_non_abs_path`,
  `is_directory_traversal`, `is_file`, `is_directory`, `is_valid_script`,
  `remove_trailing_slash`, `normalize_dest_file_path_part`, `get_perms`.

About 90 call sites in the monolith were qualified. The first attempt put all
21 into one `Rsnapshot::Validate` module (357 lines) and the policy rejected
it: `max_file_lines: file is 357 lines, limit is 300 lines`. The split by
concern is the result of that failure, not a design that was obvious in
advance.

### Wave 3 — the command directives as a table (`0035a2c`)

The thirteen `cmd_*` / `linux_lvm_cmd_*` branches inside `parse_config_file`
were copies of the same twelve lines: trim the value, check `-f`/`-x`/absolute
(or validate it as a script), assign to `%config_vars`, set `$line_syntax_ok`.
They are now three shapes (`executable`, `script`, `script_args`) in
`Rsnapshot::Config::Commands`, with the original error texts preserved.

* `parse_config_file`: 1,016 → 844 lines, complexity 199 → 159.
* Adding a command directive is a row in `%KIND` instead of a copied block.
* New test `t/config_commands` (9 subtests) covers the table: valid
  directives, a non-executable path, a relative path with the absolute-path
  hint, the LVM script directives, `cmd_preexec` with arguments. The LVM
  command directives had no test coverage at all before this.

## Complexity first (before the line-count split)

The line split was going to move 5,348 lines of subroutines into ~20 modules.
Before moving anything, the cyclomatic-complexity and nesting limits were
applied to the monolith: moving a subroutine with complexity 159 does not make
it understandable, it just moves the problem.

| Subroutine | cc before | cc after | lines before | lines after |
| --- | --- | --- | --- | --- |
| `parse_config_file` | 159 | under limit | 844 | 165 |
| `rsync_backup_point` | 86 | under limit | 402 | 100 |
| `parse_backup_opts` | 44 | under limit | 230 | 40 |
| `validate_config_file` | 41 | under limit | 233 | 74 |
| `sync_cp_src_dest` | 41 | under limit | 220 | 90 |
| `native_cp_al` | 40 | under limit | 213 | 101 |
| `rotate_lowest_snapshots` | 37 | under limit | 211 | 55 |
| `parse_cmd_line_opts` | 17 | under limit | 72 | 45 |

The mechanics are the same every time: a dispatch table where the code was a
chain of `if ($name eq ...)`, and one helper per phase where it was a long
sequence (`_rsync_apply_point_opts`, `_cp_one_node`, `_rotate_lowest_oldest`,
`_validate_no_create_root`, ...). The wave was completed: all 9 remaining offenders went the same way
(`_cfg_directive_backup` 28, `exec_backup_script` 28, `show_rsnapshot_diff` 25,
`handle_interval` 24, `backup_lowest_interval` 22, `sync_rm_dest` 21,
`copy_symlink` 18, `rotate_higher_interval` 18, `show_disk_usage` 18), and the
deepest helpers were flattened with `_rotate_move` / `_rotate_remove` /
`_rotate_cp_al`.

Current state of `rsnapshot-program.pl`: **7,457 lines, 178 subroutines,
0 subroutines over the complexity limit, 0 over the nesting limit, 13 over the
60-line limit** (`parse_config_file` 165, `rsync_cleanup_after_native_cp_al`
103, `native_cp_al` 101, `rsync_backup_point` 100, `_rsync_apply_source_kind`
97, `upgrade_config_file` 83, `show_rsnapshot_diff` 83, `get_interval_data` 81,
`write_upgraded_config_file` 75, `validate_config_file` 74, `file_diff` 69,
`add_lockfile` 69, `wrap_cmd` 62). Those 13 are the module split's job, and
nothing else is.

Three defects were found while doing it, none of them by reading the code:

* **A swallowed closing brace.** One text splice left `_validate_destination_conflicts`
  *defined inside* `validate_config_file`. That is legal Perl, the suite stayed
  green, and only the metric revealed it (the parent's complexity stayed at 41).
  `dev/check-structure` now fails the gate on any nested subroutine.
* **Tables initialised after the program flow.** The lookup tables added by the
  waves are file-scope `my` statements, and `rsnapshot-program.pl` runs its main
  flow at line ~340 and exits. Five tables were therefore still empty when the
  config was parsed: `-c` was ignored and per-backup-point options were
  silently dropped. `dev/check-structure` now fails on any file-scope array or
  hash initialised after the flow.
* **A lost write-back.** `_rsync_apply_point_opts` replaced the long-args array
  reference inside its own state hash instead of writing back to the caller, so
  a backup point's `rsync_long_args`, `include=` and `exclude=` were parsed,
  validated and dropped. Nothing in the suite covered per-backup-point options;
  the new `t/backup_point_opts` (6 subtests) does.

Suite at the end of this wave: 19 files, 78 subtests, all passing.

## Module split, wave 1: POD, state, logging

With complexity and nesting clean, the line-count split started.

| Step | Effect |
| --- | --- |
| POD → `docs/rsnapshot.pod` (1,259 lines), `Makefile.am` builds the man page from it | `rsnapshot-program.pl` 7,457 → 6,197 lines |
| `Rsnapshot::State` | the config hash plus *references* to the flags the script still owns, so no assignment had to be rewritten |
| `Rsnapshot::Log` (257 lines) | `print_*`, `log_*`, `syslog_*`, `raise_*`, each taking the state first |
| `Rsnapshot::Display` (79 lines) | `print_cmd`, `wrap_cmd`, `get_current_date` |

`rsnapshot-program.pl` is **5,921 lines**; the library is 6 modules, 1,104 lines.

Three things worth recording:

* **The strict profile rejected the first shape.** Moving the logging family in
  one file produced `Log.pm` at 342 lines with `print_err` (37), `log_msg` (36),
  `syslog_msg` (31) and `wrap_cmd` (62 lines, cc 9) over the limits. The fix was
  not a raised limit: `_print_run_string_banner`, `_append_to_logfile`,
  `_run_logger` and a separate `Display` module. The policy shaped the module,
  it did not merely audit it.
* **`wrap_cmd` had an off-by-one after the rewrite** (`length($outstr)` instead
  of `+ 1` for the trailing space), which moved a line break into an error
  message and failed exactly one subtest. Caught by `t/config_commands`.
* **`policies/rsnapshot.json` now enforces `max_file_lines: 6000`** — a ratchet
  the script has to stay under. Each module that moves out lowers it.

## Module split, waves 2 and 3: config, lock, diff, upgrade

| Wave | Modules | Script after |
| --- | --- | --- |
| 1 | `State`, `Log`, `Display`, POD out | 7,457 → 5,921 |
| 2 | `Config::Parser`, `Config::Options`, `Config::Error`, `Config::Directives` + 5 handler modules, `Config::Upgrade` | → 4,817 |
| 3 | `Lock`, `Diff` (diff + du), `Command` (arg splitting) | → 4,112 |

`rsnapshot-program.pl` is **4,112 lines**; the library is **20 modules, ~2,900
lines** (plus the 4 vendored `Agentic::*` files).

The strict lib profile rejected two entire first shapes of the move (15
violations in wave 2: two 350-line handler files, six 30-56 line directive
handlers, complexity 10-14 in three parsers; eight violations in wave 3), and
each rejection produced a better decomposition: `_parse_config_line` +
`_dispatch_directive` instead of a 167-line parse loop, one shared
`_cfg_directive_file_list` for `include_file`/`exclude_file`, a small validator
helper per directive, and a transitional policy
(`policies/rsnapshot-legacy.json`, same bans, looser size limits) for the three
moved-legacy modules until they are tidied.

### Two defects this wave surfaced

* **`copy_symlink` had been deleted** by an earlier commit whose edit replaced
  the whole subroutine with a required helper call. Nothing in 78 subtests
  copies a symlink, so the suite stayed green with a missing function. Restored
  from the parent commit.
* **`lib/Rsnapshot/` was never committed.** Upstream's `.gitignore` has an
  unanchored `rsnapshot` entry for the built script; on a case-insensitive
  filesystem that also matches the directory `lib/Rsnapshot/`, so every module
  written in waves 1-3 was silently ignored by git while the main script's call
  sites were committed. Anchored the two patterns (`/rsnapshot`,
  `/rsnapshot-diff`) and committed the 20 modules.

### What is left

Wave 4 (the `Rotate` family, ~700 lines, and `Backup::Rsync`/`Backup::Copy`,
~1,600 lines) was attempted and reverted: the per-module rewrite pass that
qualifies calls with `$state` also rewrote function names *inside string
literals* (`"Warning! sync_cp_src_dest(...)"` became `"Warning!
sync_cp_src_dest( $state, ...)"`). The fix is mechanical but has to be done
with a token-aware rewrite (PPI) rather than regexes, and with a test run
between each module. That is the next piece of work; the remaining 4,112 lines
are those two families, `validate_config_file` + helpers, the LVM helpers and
the CLI, and the script then holds the bootstrap, the state object and the main
flow.

## What the guard rails actually caught

| Event | Which rule | What it changed |
| --- | --- | --- |
| `Rsnapshot::Validate` came out at 357 lines | `max_file_lines` | forced the split into `Value` and `Path` |
| `parse_config_file` at 1,016 lines / complexity 199 | `max_sub_lines`, `max_complexity`, `max_nesting` | gave waves 1–3 an objective target and a before/after number |
| 13 duplicated `cmd_*` blocks | `max_sub_lines` on `parse_config_file` | became a table plus 9 new tests |
| `is_valid_script()` called with one argument at four LVM sites | `Agentic::Contract` arity check | the output-reference argument is now declared `Optional[ScalarRef]` |
| `system(join " ", @cmd_stack, ">/dev/null")` | `system_exec` | removed the shell from the LVM path |
| A new `system()` or backtick in the script | `system_exec`, `backtick` | fails the gate (enforced since wave 1) |

## What the exercise found in the tooling

Three things about Agentic Perl itself, all found by using it on real code:

1. **`require 5.012000;` was reported as a dynamic require.** The rule now skips
   includes that carry a version (fixed in `agentic-perl` `d37093c`, with a
   test).
2. **Contracts had no optional positional arguments.** `Command::shell($cmd)`
   needed a one-argument form with an optional options hash. Contracts now
   accept a call with trailing `Optional[T]` arguments omitted and report the
   range (`expected 1..2 arguments, got 0`) (`feat(contract)` in
   `agentic-perl`).
3. **A contract can be stricter than the code it documents.** Four LVM call
   sites omit `is_valid_script`'s output reference; on master that works
   because an lvalue dereference of `undef` autovivifies. The contract turned
   it into a hard error, which is how the omission became visible — the fix was
   to declare the argument optional, not to add the argument everywhere.

## What is left

55 metric violations remain in `rsnapshot-program.pl`. The largest:

```
parse_config_file                 844 lines   complexity 159
validate_config_file              233 lines   complexity  41
sync_cp_src_dest                  220 lines   complexity  41
exec_backup_script                181 lines   complexity  28
handle_interval                   162 lines   complexity  24
show_rsnapshot_diff               145 lines   complexity  25
rotate_higher_interval            133 lines   complexity  18
```

They are not blocked by tooling, they are blocked by a design decision: these
subroutines share about 300 references to `%config_vars` and a dozen file-level
flags. Extract them and the state has to be passed explicitly or wrapped in an
object, which is a different change from "move the function". The next two
waves, in order:

* **Wave 4 — `Rsnapshot::Config`.** Move `parse_config_file` and
  `validate_config_file` behind a config object, keeping the directive table
  approach from wave 3 and extending it to the remaining 27 directives
  (`snapshot_root`, `interval`/`retain`, `backup`, `backup_script`,
  `backup_exec`, the include/exclude family, ...). This is the big one.
* **Wave 5 — the snapshot and rotation logic.** `sync_cp_src_dest`,
  `native_cp_al`, `rotate_*`, `handle_interval`, `backup_lowest_interval`.
  These need the suite, plus new tests for the behaviour the suite does not
  cover.

Open items that the case study does **not** solve:

* **Packaging.** `rsnapshot-program.pl` now loads modules from `lib/` next to
  itself (`use FindBin; use lib ...`), which works in a checkout. Installing
  `lib/Rsnapshot` and `lib/Agentic` alongside the script belongs in the
  packaging work (upstream issue `#379`).
* **No hardware coverage.** The command-layer change is verified by the 72
  tests, none of which run lvcreate, lvremove, mount or umount. A behaviour
  change in the LVM path would not be caught here.
* **`utils/` and `t/` are outside the profile.** `utils/rsnapreport.pl` still
  uses two `format` declarations; the test scripts legitimately use shell
  operators and are excluded.
* **Upstream.** Nothing has been sent upstream. The three refactor commits are
  independent of the vendored modules and could be proposed as PRs.

## Reproduce it

```sh
cd ~/git/riunx/public/rsnapshot
git checkout agentic-perl

dev/agentic-gate            # two policy passes + the regression suite
dev/run-tests.sh oracle     # a single test by name

# before/after measurement of the monolith under the full strict rules
for rev in master agentic-perl; do
  git show $rev:rsnapshot-program.pl > /tmp/m-$rev.pl
done
perl -Ilib -MAgentic::Architecture -e '
  for my $rev (qw(master agentic-perl)) {
    my $rules = Agentic::Architecture->default_rules;
    $rules->{require_use} = ["strict","warnings"];
    $rules->{forbid_modules} = [];
    my $a = Agentic::Architecture->new(
        policy => { name => "measure", rules => $rules } );
    my @v = $a->check_file("/tmp/m-$rev.pl");
    my %c; $c{$_->{rule}}++ for @v;
    printf "%-13s violations=%d  %s\n", $rev, scalar @v,
        join( ", ", map { "$_:$c{$_}" } sort keys %c );
  }'
```

## Reading

The interesting result is not the line count. It is that three of the four
waves were driven by a number the tooling produced — 357 lines, 1,016 lines,
13 copies of the same block, an arity mismatch — and that after each of them
the regression suite was still green, in seconds, without a human reading 7,853
lines. That is the property an agent needs in order to be allowed to touch this
kind of code.

## Addendum: the structural checks earn their place

The gate check added after the swallowed-brace accident caught a second one
during this wave: `my @BACKUP_LVM_REQUIRED = qw(...)`, added next to its
handler, was initialised *after* the program flow and therefore empty when a
`backup vg/lv/...` point was validated. Nobody would have noticed without the
check — the suite has no LVM configuration to exercise it.
