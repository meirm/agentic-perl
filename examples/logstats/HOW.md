# HOW — logstats

## Layers

    bin/logstats            entry point, argument parsing
    LogStats::Cli           capability-scoped run(): reads input, writes output
    LogStats::AccessLog     parse one log line into a record (contract)
    LogStats::Aggregate     pure functions over records (contracts)

## Contracts

* `parse_line(Str) -> HashRef` with keys ip, method, path, status, bytes
* `summarise(ArrayRef[HashRef]) -> HashRef` with total, bytes, by_class, top_paths

## Permissions

`LogStats::Cli` creates a `workspace` capability rooted at `--root`. It never
opens files directly; all I/O goes through the capability, so a log path outside
the root is refused with `Agentic::Capability: DENIED fs_read`.

## Policies

`policies/logstats.json` enforces the same bans as the repository `self` policy
plus a layer rule: `LogStats::Aggregate` is pure (no capability, no I/O modules).

## Verification

    perl -I../../lib -Ilib prove -r t
    perl -I../../lib ../../bin/agentic-perl-lint --policy policies/logstats.json --root . lib bin t
