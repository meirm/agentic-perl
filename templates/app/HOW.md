# HOW — <project>

## Layers

    bin/<app>            entry point: argument parsing, exit codes
    App::Cli             orchestration; owns the capability object
    App::<Domain>        pure logic; contracts in and out

## Contracts

* `App::<Domain>::function( Type ) -> Type`

## Permissions

`App::Cli` creates an `Agentic::Capability` rooted at the workspace root and
performs all I/O through it. Nothing else opens files or runs processes.

## Policies

`policies/app.json` is the executable form of this document. Run:

    perl -I<path-to-agentic-perl>/lib <path>/bin/agentic-check --policy policies/app.json

## Verification

    prove -l t
    agentic-check --policy policies/app.json
