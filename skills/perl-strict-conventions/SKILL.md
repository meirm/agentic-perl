---
name: perl-strict-conventions
description: Human-readable Perl 5 coding conventions for AI agents, applied without any tooling or modules installed. Use when a task says "strict Perl conventions", "idiomatic modern Perl", or when the Agentic Perl modules are not available but the code must stay consistent.
---

# Strict Perl conventions (no tooling)

These are the same rules the `agentic-perl` skill enforces mechanically, written
so they can be followed with nothing but the Perl interpreter.

## Rules

1. **Pragma header.** Every file starts with:

       use v5.34;
       use strict;
       use warnings;
       use autodie qw(open close);

2. **No string `eval`.** Use block `eval { ... }` and check `$@` immediately
   (`my $result = eval { ... }; if (my $error = $@) { ... }`).
3. **No shell.** Never use backticks, `qx//`, `system` with one string, or
   two-argument `open`. If a process must run, use the multi-argument list form
   and an explicit allowlist; if a file must be opened, use three-argument
   `open`.
4. **No `goto`, `tie`, `format`, typeglobs or symbolic references.** Use
   dispatch tables of coderefs and lexical filehandles.
5. **No dynamic `require`.** Declare dependencies with `use`.
6. **Subroutine signatures and explicit returns.** `sub f ($x, $y) { ... }`.
   Type-check arguments at the boundary: return early, die with a message that
   names the function, the argument position, the expected type and what was
   received.
7. **Small subroutines.** Aim for under ~30 lines, nesting under 3 levels,
   cyclomatic complexity under ~10. Split rather than indent.
8. **Named arguments beyond two parameters.**
9. **Pure logic separated from I/O.** Domain functions take data and return
   data; only the entry layer touches files, processes and environment.
10. **Errors are explicit.** `die "context: reason\n"` with the line number when
    parsing input. Never `or die` without a message.
11. **No shell-out for filesystem work.** Use `Path::Tiny`/core file functions
    with three-argument calls.
12. **Tests with Test2.** One test file per module under `t/`; test the failure
    paths (bad types, missing arguments, files outside the root) not just the
    happy path.
13. **Documentation is WHY/HOW.** Objectives and acceptance criteria in
    `WHY.md`, architecture, contracts and permissions in `HOW.md`. Do not
    narrate implementation in prose.

## Verification without the modules

    perl -c <file>
    prove -l t
    perlcritic --severity 3 --theme=core <paths>     # if Perl::Critic is installed
