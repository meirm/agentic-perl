# Templates

`app/` is the skeleton for a new Agentic Perl project:

```
app/
├── WHY.md                     objectives and acceptance criteria (you edit)
├── HOW.md                     architecture, contracts, permissions (you edit)
├── policies/app.json          executable form of HOW.md
├── bin/app                    entry point
├── lib/App/Cli.pm             orchestration, owns the capability
├── lib/App/Domain.pm          pure logic with contracts
└── t/00-basic.t               tests, including the failure paths
```

## Use it

```sh
bin/agentic-new ../my-service
```

That copies the skeleton and renames the `App::` namespace to `My::Service`
(`--module Some::Other` overrides the derived name). Then:

```sh
cd ../my-service
export PERL5LIB=<path-to-agentic-perl>/lib
perl bin/app                 # hello world
prove -l t                   # 3 tests
<path-to-agentic-perl>/bin/agentic-check --policy policies/app.json --tests t
```

`agentic-check` prints `RESULT: VERIFIED` when the policy lint and the test
suite both pass.

## What to edit first

1. `WHY.md` — objectives and acceptance criteria. One paragraph, numbered
   criteria that can become tests, and an out-of-scope list.
2. `HOW.md` — the layers you actually want. Then encode the same boundaries in
   `policies/app.json` as `layers` rules.
3. `lib/App/Domain.pm` — start with the pure logic: contracts in, contracts out,
   no capability, no I/O.
4. `lib/App/Cli.pm` — the only file that creates a capability.
5. `t/` — write the failure tests before the happy path: wrong types, missing
   named arguments, paths outside the root.
