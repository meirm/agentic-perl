---
name: agentic-perl
description: Write, modify and troubleshoot Perl 5 code under the Agentic Perl profile (Agentic::Strict, Agentic::Contract, Agentic::Capability) with machine enforcement via agentic-perl-lint and agentic-check. Use for any task that says "agentic perl", asks for a Perl tool/service, or reports "Agentic::Contract: ...", "Agentic::Capability: DENIED ...", "Agentic::Strict denied compilation", or "not verified - do not commit".
---

# Agentic Perl

Perl 5 with three runtime/compile-time guard rails and one verification gate.
The point is not stylistic purity: every rule here exists so an agent's mistake
becomes an explicit, machine-readable error instead of silent behaviour.

## When to use

- Writing a new Perl program, module, CLI or ETL step.
- Modifying existing Perl code in a repo that has a `policies/*.json`.
- Fixing an error message from `Agentic::Contract`, `Agentic::Capability`,
  `Agentic::Strict`, `agentic-perl-lint` or `agentic-check`.

## Procedure

1. **Read the WHY/HOW pair first.** If the project has `WHY.md` / `HOW.md`, they
   define objectives and architecture. If a policy file exists
   (`policies/*.json`), it is the executable form of HOW.md — read it before
   writing code.
2. **Every file starts with the pragma.**

       use Agentic::Strict;

   That installs `strict`, `warnings`, `autodie`, `say`, `state`, `signatures`
   and a compile-time pre-flight that refuses the file if it contains string
   `eval`, backticks/`qx`, `system`/`exec`, pipe opens, two-argument open,
   `goto`, `tie`, `format`, dynamic `require`, typeglob access or `no strict`.
3. **Declare interfaces as contracts, not comments.**

       fun slugify => (
           args    => [Str],
           returns => Str,
           code    => sub ($text) { ... },
       );

   `args` = positional type list, `named` = hashref of name => type (call with a
   single hashref), `returns`, optional `postcondition => sub ($result, @args)`.
   Types are Type::Tiny objects from `Types::Standard` (`Str`, `Int`, `Num`,
   `Bool`, `ArrayRef`, `HashRef`, `Optional[Int]`, `Maybe[Str]`, ...).
4. **All I/O goes through a capability.**

       my $cap = Agentic::Capability->new( profile => 'workspace', root => $root );
       my $text = $cap->read_file('data/in.log');
       $cap->write_file('out/report.json', $json);        # atomic
       my $out  = $cap->run_capture('git', ['status', '--short']);

   Never call `open`, `system`, backticks or `exec` directly in application
   code; the policy forbids it and the module exists so you do not need to.
5. **Verify before claiming success.**

       perl -Ilib bin/agentic-perl-lint --policy policies/<app>.json
       prove -l t
       # or, both at once:
       perl -Ilib bin/agentic-check --policy policies/<app>.json

6. **Fix the first violation, re-run, repeat.** Do not weaken the policy to make
   a violation disappear unless the user asked for that.

## Working rules

- One layer, one job: domain functions stay pure (no capability, no I/O); the
  CLI layer owns the capability. Layer rules in the policy enforce this.
- Subroutines over ~30 lines or complexity over ~10 are a signal to split, not
  to raise the limit.
- Prefer named arguments once a subroutine takes more than two arguments.
- When a log line or input is malformed, die with the line number:
  `die "line $n: ..."` — agents and humans both need the position.
- Load modules with `use` at compile time; never `require $variable`.
- Keep `Agentic::Strict` on: without it signatures are parsed as prototypes and
  silently do nothing.

## Pitfalls

- **Signatures without the feature are prototypes.** `sub f ($x) {...}` in a
  file without `use Agentic::Strict` (or `use feature 'signatures'`) binds
  nothing: `$x` stays undef. Symptom: empty strings and no error.
- **`fun` installs the sub in the caller's package.** Call it fully qualified
  from another package: `LogStats::Cli::run({...})`.
- **Named contracts take exactly one hashref.** Passing `key => $value` instead
  of `{ key => $value }` produces an arity error.
- **`Optional[T]` means the key may be missing or undef**; a missing required
  key is reported as `missing named argument`.
- **Path resolution is relative to the capability root**, not to the process
  cwd. `--root .` from a different directory changes what "inside" means.
- **The static pre-flight runs at compile time on the file that uses the
  pragma.** A forbidden construct in a file means the file does not compile at
  all; the error names the line and the replacement.
- `no warnings 'experimental::signatures';` is allowed; bare `no warnings;` is
  not.
- Do not add `-static => 0` to make a file load; that disables the guard for the
  whole file.

## Error messages and what to do

| Message | Fix |
| --- | --- |
| `Agentic::Strict denied compilation of <file>: [backtick] ...` | replace backticks/`qx` with `$cap->run_capture('cmd', [...])` |
| `[system_exec] system() is forbidden` | `$cap->run('cmd', [@args])` |
| `[two_arg_open]` | three-argument `open` or `$cap->open_file($path, $mode)` |
| `Agentic::Contract: f: argument 2 must be Int, got value 'x'` | convert or validate at the boundary |
| `Agentic::Contract: f: missing named argument 'port'` | add the key or type it `Optional[Int]` |
| `Agentic::Capability: DENIED fs_write of '<path>'` | write inside the root, or grant the path explicitly |
| `Agentic::Capability: DENIED exec of '<cmd>'` | use an allowlisted command or add a grant (and say why) |
| `RESULT: NOT VERIFIED - do not commit` | read the violations above it |

## See also

`HOW.md`, `policies/README.md`, `examples/logstats/`, `templates/app/`.
