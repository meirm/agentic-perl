You are working in a directory prepared with the Agentic Perl profile:

- lib/Agentic/*.pm are the enforcement modules (Strict, Contract, Capability,
  Architecture). Use them; do not modify them.
- policies/jobq.json is the executable architecture contract. It is checked
  statically; violations block the build.
- WHY.md states the objective and acceptance criteria; HOW.md describes the
  architecture, contracts and permissions. Keep them current.
- The "agentic-perl" skill documents the modules and the workflow.

Before you finish, this must pass from the project root:

    perl -Ilib bin/agentic-perl-lint --policy policies/jobq.json
    prove -l t

Write Perl 5. Every source file starts with `use Agentic::Strict;`, interfaces
carry Agentic::Contract contracts, and all filesystem/process access goes
through Agentic::Capability.
