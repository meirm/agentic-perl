# Policies

A policy is a JSON file that describes what code in this project may contain.
`Agentic::Architecture` reads it with PPI and reports violations; the exit
status of `agentic-perl-lint` is what blocks a commit or a build.

Policies ship with the repository:

| File | Purpose |
| --- | --- |
| `default.json` | The standard Agentic Perl profile: construct bans, required pragmas, size limits, no network modules. |
| `strict.json` | Tighter version: requires `Agentic::Strict`, halves the size limits, forbids template engines and Moose/Moo. Good for agent-only codebases and CI. |
| `self.json` | What this repository uses to lint itself. Excludes the enforcement modules themselves and the benchmark fixtures that are intentionally broken. |

A project adds its own file (see `templates/app/policies/app.json`),
usually named after the project, and passes it explicitly:

```sh
agentic-perl-lint --policy policies/<app>.json
agentic-check --policy policies/<app>.json
```

A policy name without a path is resolved to `policies/<name>.json` relative to
`--root`, then relative to the agentic-perl distribution.

## Format

```json
{
  "name": "app",
  "version": 1,
  "description": "why this profile exists",
  "rules": {
    "string_eval": 1,
    "require_use": ["Agentic::Strict"],
    "max_sub_lines": 30,
    "forbid_modules": ["DBI", "LWP::*"],
    "layers": [
      { "path": "lib/App/Domain", "may_use": ["App::Domain"], "forbid_modules": ["Agentic::Capability"] }
    ]
  }
}
```

Unknown rule names are rejected at load time, so a typo cannot silently disable
a rule.

## Rules

### Construct bans (static, AST based)

| Rule | Flags | Replacement |
| --- | --- | --- |
| `string_eval` | `eval $string` | block `eval { }` or a dispatch table |
| `symbolic_ref` | `*{...}` and typeglob access | lexical variables and filehandles |
| `backtick` | backticks and `qx//` | `Agentic::Capability->run_capture` |
| `shell_pipe_open` | `open` with a `|`/`-|` mode | `run_capture` |
| `two_arg_open` | two-argument `open` | three-argument `open` or `Capability->open_file` |
| `system_exec` | `system`, `exec`, `readpipe` | `Capability->run` |
| `goto` | `goto LABEL`, `goto &sub` | subroutine calls |
| `tie` | `tie` | a plain object or module function |
| `dynamic_require` | `require $expr` | `use` at compile time |
| `format` | `format` declarations | `sprintf` |
| `no_strict` | `no strict`, bare `no warnings` | a targeted `no warnings 'category'` |

Words in strings, comments, after `->` (method names) and as hash keys are not
flagged.

### Pragmas

| Rule | Value | Meaning |
| --- | --- | --- |
| `require_use` | array of module names | each file must `use` every listed module. `strict` and `warnings` are also satisfied by `Agentic::Strict`, `Modern::Perl`, `strictures`, `common::sense`; `autodie` and `feature` by `Agentic::Strict`. |

### Metrics

| Rule | Value | Meaning |
| --- | --- | --- |
| `max_sub_lines` | integer | maximum lines in a `sub` (0 disables) |
| `max_complexity` | integer | cyclomatic complexity ceiling: 1 + branches + boolean operators |
| `max_nesting` | integer | maximum block nesting inside a `sub` |
| `max_file_lines` | integer | maximum file length |

### Module boundaries

| Rule | Value | Meaning |
| --- | --- | --- |
| `forbid_modules` | array of names/globs | modules that may not be used anywhere (`LWP::*` matches `LWP::UserAgent`) |
| `layers` | array of objects | per-directory rules, see below |
| `allow_system_in` | array of path fragments | files where `system`/`exec`/`readpipe` are permitted (for harnesses) |
| `exclude_paths` | array of globs | files skipped entirely by the lint (`lib/Agentic/*.pm`, fixtures) |

A layer object:

```json
{
  "path": "lib/App/Domain",
  "may_use": ["App::Domain", "Types::Standard"],
  "forbid_modules": ["Agentic::Capability", "DBI"]
}
```

`path` is a file or directory prefix relative to `--root`. `may_use` is an
allowlist of module name prefixes; pragmas, `v5.x`, a small set of core utility
modules and `Agentic::Strict`/`Agentic::Contract` are always allowed. The
intended use is to keep the domain layer pure: no capability object, no
database handle, no HTTP client.

## Writing a policy that survives contact with agents

1. Start from `default.json`, add `require_use: ["Agentic::Strict"]`, then turn
   on one layer at a time.
2. Keep limits that the existing code already meets. A policy that fails on day
   one teaches the agent to disable rules.
3. Every rule should name a replacement in its message (the built-in messages
   already do). `agentic-perl-lint --json` gives the agent the rule, the file,
   the line and the message.
4. A rule you cannot express as a construct ban, metric or layer rule is a
   contract (`Agentic::Contract`) or a test, not a policy.
