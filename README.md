# Agentic Perl

Perl 5 for AI coding agents: a restricted, machine-enforced programming
environment built from four small modules, a JSON policy format, and a
benchmark that measures whether any of it actually helps.

Perl's problem as an agent language was never the syntax. It is that
`perl -c` will happily accept code that is semantically wrong. Agentic Perl
narrows that gap without inventing a new language:

| Module | What it enforces |
| --- | --- |
| [`Agentic::Strict`](lib/Agentic/Strict.pm) | `strict` + `warnings` + `autodie` + signatures, and a compile-time refusal of string `eval`, backticks, `system`/`exec`, pipe opens, two-argument `open`, `goto`, `tie`, `format`, dynamic `require`, typeglobs and `no strict` |
| [`Agentic::Contract`](lib/Agentic/Contract.pm) | Runtime argument/return type contracts with a structured error: function, argument position or name, expected type, actual value |
| [`Agentic::Capability`](lib/Agentic/Capability.pm) | Filesystem, process and network permissions for a program: canonicalised path checks, atomic writes, no shells, allowlisted executables |
| [`Agentic::Architecture`](lib/Agentic/Architecture.pm) | Static policy enforcement via PPI: banned constructs, required pragmas, size/complexity/nesting limits, module boundaries between layers |

Everything is plain Perl 5 with core dependencies plus `PPI` and `Type::Tiny`.
Nothing patches the interpreter; the same code runs with or without the guard
rails.

## Quick start

```sh
git clone <this repo> agentic-perl
export PERL5LIB="$PWD/agentic-perl/lib"

# 1. see a working application that uses all four modules
perl examples/logstats/bin/logstats --root examples/logstats data/sample.log

# 2. run its tests and its policy
(cd examples/logstats && PERL5LIB=../../lib prove -l t)
PERL5LIB=../../lib ../../bin/agentic-perl-lint --policy policies/logstats.json --root . lib bin t

# 3. check this repository against its own policy (lint + prove)
cd agentic-perl && ./bin/agentic-check --policy self
```

Write a new program:

```perl
# lib/JobQ/Store.pm
package JobQ::Store;
use Agentic::Strict;                 # pragmas + static pre-flight
use Agentic::Contract;               # contracts
use Agentic::Capability;             # permissions
use JSON::PP ();
use Types::Standard qw(Str HashRef InstanceOf);

fun open_store => (
    named   => { root => Str },
    returns => InstanceOf ['JobQ::Store'],
    code    => sub ($args) {
        my $cap = Agentic::Capability->new( profile => 'workspace', root => $args->{root} );
        return bless { cap => $cap }, 'JobQ::Store';
    },
);

fun add => (
    args    => [ InstanceOf ['JobQ::Store'], Str, Str ],
    returns => HashRef,
    code    => sub ($self, $id, $payload) {
        die "jobq: job '$id' already exists\n" if $self->{cap}->path_exists("$id.json");
        my $job = { id => $id, payload => $payload, state => 'pending', created => time };
        $self->{cap}->write_file( "$id.json", JSON::PP->new->encode($job) );
        return $job;
    },
);
```

What each guard rail does when the agent gets it wrong:

```console
$ perl -c bin/jobq
Agentic::Strict denied compilation of bin/jobq:
  bin/jobq:14: [backtick] backticks / qx are forbidden; use Agentic::Capability->run_capture
  (set AGENTIC_PERL_NO_STATIC=1 or `use Agentic::Strict -static => 0;` to bypass)
BEGIN failed--compilation aborted at bin/jobq line 2.

$ perl -Ilib bin/jobq add a payload
Agentic::Contract: add: argument 2 must be Str, got undef at lib/JobQ/Cli.pm line 31

$ perl -Ilib bin/jobq --root data list
Agentic::Capability: DENIED fs_read of '/srv/jobq/../secrets.txt': path is outside the readable roots [profile workspace]

$ ./bin/agentic-perl-lint --policy policies/jobq.json
lib/JobQ/Domain.pm:8: [ERROR] layers: module Agentic::Capability is not allowed in layer lib/JobQ/Domain (may_use: JobQ::Domain, Types::Standard)
lib/JobQ/Domain.pm:44: [ERROR] max_sub_lines: sub reconcile is 71 lines, limit is 30 lines
2 violations (policy: jobq)
```

## What is in this repository

```
agentic-perl/
├── lib/Agentic/            Strict.pm  Contract.pm  Capability.pm  Architecture.pm
├── bin/                    agentic-perl-lint   agentic-check   agentic-new   agentic-evaluate
├── dev/                    code-spans (PPI token spans for safe rewrites)   check-structure
├── policies/               default.json  strict.json  self.json  README.md (rule reference)
├── skills/                 agentic-perl/  perl-strict-conventions/  agentic-perl-adoption/
├── templates/              a project skeleton: WHY.md, HOW.md, policy, lib, bin, t
├── examples/logstats/      working application: access-log summariser with contracts + capabilities
├── benchmarks/             three tasks x three conditions, harness, results
├── docs/                   rationale.md (the argument) · case-study-rsnapshot.md (a real repo under the profile)
├── t/                      the test suite of the modules themselves
├── cpanfile  Makefile      dependencies and shortcuts
```

### Policies

`policies/*.json` is HOW.md made executable. A policy names rules and
thresholds: which constructs are banned, which pragmas are required, how large
a subroutine may get, which modules a layer may use.
See [`policies/README.md`](policies/README.md) for the full rule reference.

```sh
agentic-evaluate --json ../some-perl-repo  # probe a candidate repo: verdict, violations, size plan
agentic-perl-lint --policy strict          # or policies/strict.json
agentic-perl-lint --policy strict --json   # machine-readable, for agents
agentic-check --policy strict              # lint + prove -l t, one gate
```

`agentic-check` is the "commit permitted only after verification" step: it runs
the static policy and the test suite and prints `RESULT: VERIFIED` or
`RESULT: NOT VERIFIED - do not commit`.

### Skills

`skills/` contains the agent-facing instructions:

* [`skills/agentic-perl/SKILL.md`](skills/agentic-perl/SKILL.md) — how to write,
  modify and debug Agentic Perl: the pragma, contracts, capabilities, the
  verification gate, and the error-message-to-fix table.
* [`skills/perl-strict-conventions/SKILL.md`](skills/perl-strict-conventions/SKILL.md)
  — the same discipline written as human conventions, for projects where the
  modules are not installed.
* [`skills/agentic-perl-adoption/SKILL.md`](skills/agentic-perl-adoption/SKILL.md)
  — how to **evaluate a candidate repository** and onboard it wave by wave:
  probe it with `agentic-evaluate`, build the safety net, ratchet the policy,
  cut complexity before moving code, move families into modules, and the
  tooling rules (token-aware rewrites, the `.gitignore` trap, gate checks).

Pi loads them with `--skill skills/agentic-perl` or by copying the directory to
`~/.pi/agent/skills/`.

### Templates

```sh
bin/agentic-new ../my-service          # copies templates/app, renames App:: to My::Service
cd ../my-service && ./bin/app && prove -l t
```

### Examples

[`examples/logstats/`](examples/logstats) summarises an nginx access log. It
shows the intended shape of a program: a pure domain layer with contracts, a CLI
layer that owns the capability object, a policy with a purity rule for the
domain layer, and tests that cover the failure paths (bad types, missing
arguments, files outside the root).

### Benchmarks

`benchmarks/` answers the only question that really matters: does any of this
help an agent?

* Three tasks: **write from zero**, **modify existing code**, **troubleshoot a
  failing program**.
* Three conditions: **baseline** (nothing), **conventions** (a conventions skill
  only), **agentic** (pragmas + contracts + capabilities + policy + skills).
* Measured: input/output tokens, cost, turns, tool calls, wall time, hidden
  acceptance-suite results, policy violations, source size, dependencies.

```sh
benchmarks/harness/bench.pl --runs 3 --model <provider/model>
```

The full protocol, metric definitions, honest-reporting rules and threats to
validity are in [`benchmarks/README.md`](benchmarks/README.md); recorded runs
are in [`benchmarks/results/`](benchmarks/results/README.md). The recorded
reference-solution run proves the grader works; the agent measurements are the
open question this repository exists to close.

## Install

```sh
cpanm --installdeps .      # PPI, Type::Tiny, Types::Standard, Test2::V0
make test                  # prove -l t
make lint                  # policies/self.json over the whole repository
make check                 # lint + tests
```

Optional and complementary: `Perl::Critic` (its policy set overlaps this one),
`Perl::Tidy` (canonical formatting), `Devel::Cover`.

## Case study: rsnapshot

[`docs/case-study-rsnapshot.md`](docs/case-study-rsnapshot.md) applies the profile
to [rsnapshot](https://github.com/rsnapshot/rsnapshot): a 7,853-line single-script
backup tool with 43 open issues and 12 open PRs. Three waves — a ratchet policy,
process execution moved into one audited module, 21 pure predicates extracted,
and the 13 duplicated `cmd_*` config blocks replaced by a table — took the
script from 68 strict-rule violations to 55 (all of them size metrics),
extracted 673 lines into four modules, and grew the regression suite from 63 to
72 subtests, green at every commit. Two bugs in this toolkit and one
over-strict contract were found by doing it.

## Design rules worth keeping

1. **Enforce what you write down.** A rule that lives only in a document is
   enforced by nobody. If it matters, it is a policy rule, a contract or a test.
2. **Every error names the fix.** Ban a construct and say what to use instead;
   report a type violation and say which argument, which type, which value.
3. **Deny by default at the boundary.** Filesystem, processes and network go
   through a capability object; a missing grant is an error with the grant list.
4. **No new language.** Same interpreter, same syntax, same CPAN. The guard
   rails are modules, and they can be removed.
5. **Measure, do not assume.** Source length is not token count, and a smaller
   file is not a smaller bill. Record the numbers.

## Status

Modules, CLI tools, policies, skills, templates, example and benchmark harness
are complete and tested (`make check`).

The benchmark has been validated end to end with the reference solutions
(9/9 pass, zero policy violations for the agentic ones) and piloted with one
small free model on one task: the `baseline` run failed one clause of the spec,
the `agentic` run was aborted by the provider once the skill context was added.
Both are recorded in [`benchmarks/results/`](benchmarks/results/README.md) with
the reasoning about what they do and do not show.

The matrix itself — 3 tasks x 3 conditions x N runs on a capable model — is the
open work. If you have a model budget, running
`benchmarks/harness/bench.pl --runs 3 --model <provider/model>` and committing
the JSONL is the most useful contribution you can make.

## License

Same terms as Perl itself.
