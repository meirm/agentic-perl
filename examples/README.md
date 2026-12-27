# Examples

## `logstats` — an nginx access-log summariser

A complete, small application that uses every module in this repository:

```
logstats/
├── WHY.md                     objectives and acceptance criteria
├── HOW.md                     layers, contracts, permissions, verification
├── policies/logstats.json     executable policy, including a purity rule for the domain layer
├── bin/logstats               entry point: argument parsing and exit codes
├── lib/LogStats/
│   ├── AccessLog.pm           parse one line / parse a whole log   (contracts)
│   ├── Aggregate.pm           counting and ranking                (pure: no capability, no JSON)
│   └── Cli.pm                 reads the log and writes the output (owns the capability)
├── t/01-parse.t               parse + contract + summariser tests
├── t/02-cli.t                 capability denials, argument contracts, error paths
└── data/sample.log            six requests, four status classes
```

Run it:

```sh
export PERL5LIB=$PWD/lib
perl examples/logstats/bin/logstats --root examples/logstats data/sample.log
```

```json
{
   "by_class" : { "2xx" : 3, "3xx" : 0, "4xx" : 2, "5xx" : 1, "other" : 0 },
   "bytes" : 4838,
   "top_paths" : [ { "path" : "/index.html", "requests" : 3 }, ... ],
   "total" : 6
}
```

Read the failure paths, they are the point:

```sh
# outside the capability root -> denied, exit 1
perl examples/logstats/bin/logstats --root examples/logstats/data examples/logstats/WHY.md

# malformed input -> the line number is reported
printf 'garbage\n' > /tmp/bad.log && cp /tmp/bad.log examples/logstats/data/bad.log
perl examples/logstats/bin/logstats --root examples/logstats examples/logstats/data/bad.log

# the domain layer is not allowed to touch the capability
perl -Ilib bin/agentic-perl-lint --policy examples/logstats/policies/logstats.json --root examples/logstats lib
```

Adding a statistic is a change to `Aggregate.pm` only: the CLI, the policy and
the tests do not need to move. That is the acceptance criterion "adding a new
statistic must not require touching the CLI module".
