# Why Perl, why now

This page is the argument behind the project. It is an engineering assessment,
not a measured result. The measurement lives in [`benchmarks/`](../benchmarks/README.md).

## 1. The criteria change when the programmer is a model

| Characteristic | Human programming | AI programming |
| --- | --- | --- |
| Concise syntax | Potentially difficult to read | Potentially lower token consumption |
| Regular expressions | Difficult to master | Well represented in historical training material |
| Multiple ways to express an operation | Inconsistent coding styles | Requires enforceable conventions |
| Dynamic typing | Rapid development | Reduced static verification |
| Implicit context | Cognitive burden | Potential source of subtle errors |
| Backward compatibility | Legacy burden | Stable historical knowledge |
| Small runtime footprint | Operational advantage | Operational advantage |
| Mature libraries | Productivity advantage | Less need to reinvent functionality |

Perl's philosophy, *There's More Than One Way To Do It*, is both an advantage
and a disadvantage for AI programming. This repository treats it as a
disadvantage to be *constrained* rather than a freedom to be celebrated.

## 2. Comparative evaluation

Qualitative, not an LLM benchmark:

| Characteristic | Perl | Python | Go | Rust |
| --- | --- | --- | --- | --- |
| Code expressiveness | Very high | High | Moderate | High |
| Text processing | Excellent | Very good | Good | Good |
| System automation | Excellent | Very good | Very good | Good |
| Static verification | Weak | Moderate with tooling | Strong | Excellent |
| Runtime simplicity | High | Moderate | High | High |
| LLM ecosystem | Limited | Excellent | Good | Good |
| Historical training material | Substantial | Extensive | Substantial | Substantial |
| Syntax predictability | Low | High | Very high | High |
| Rapid prototyping | Excellent | Excellent | Good | Moderate |
| Architectural enforcement | Custom tooling | Custom tooling | Good foundations | Strong foundations |

Perl's biggest disadvantage is not its syntax. It is the limited ability of
its compiler to detect semantically incorrect code before execution. That is
what `Agentic::Architecture`, `Agentic::Contract` and `Agentic::Capability`
exist to narrow.

## 3. Token efficiency

Counting words in a file.

Perl:

```perl
use v5.36;

my %count;
while (<>) {
    $count{lc $_}++ for /\w+/g;
}
```

Python:

```python
import re
import fileinput
from collections import Counter

count = Counter()
for line in fileinput.input():
    count.update(re.findall(r"\w+", line.lower()))
```

Perl expresses this with native language constructs and no imports. Potential
benefits: smaller source files, less context when loading a repository, shorter
patches, fewer dependencies, lower inference cost.

Caveat: character count is not token count. Perl's punctuation-heavy syntax may
tokenize less efficiently than it looks. The benchmark records actual
provider-reported token usage (`tokens.input`, `tokens.output`) rather than
assuming the answer.

## 4. Stability as an overlooked advantage

Perl's evolution is conservative, and decades of documentation, examples and
libraries remain applicable. Code examples from twenty years ago frequently
still run. Compare that with rapidly evolving JavaScript frameworks, where an
agent can generate plausible code against an incompatible generation of an API.

The risk in the other direction is that an agent reproduces outdated Perl
idioms (bareword filehandles, two-argument `open`, `&sub` calls,
package variables). The policy file and `Agentic::Strict` reject exactly those.

## 5. A restricted environment instead of a new language

| Mechanism | Purpose |
| --- | --- |
| `Agentic::Strict` | `strict`, `warnings`, `autodie`, signatures, plus a compile-time refusal of forbidden constructs |
| `warnings` | Detect questionable behaviour |
| `autodie` | Automatic error handling for supported operations |
| Subroutine signatures | Explicit function interfaces |
| `Agentic::Contract` | Runtime type constraints on arguments and return values |
| `Agentic::Capability` | Runtime permissions for filesystem, processes and network |
| `Agentic::Architecture` | Static architectural policies (PPI) |
| [Perl::Critic](https://github.com/Perl-Critic/Perl-Critic) | Programmable coding policies (optional, complementary) |
| [PPI](https://github.com/Perl-Critic/PPI) | Parse, inspect and transform source |
| `Perl::Tidy` | Canonical formatting (optional) |
| `Test2` | Automated testing |
| `Devel::Cover` | Code coverage (optional) |

An Agentic Perl profile prohibits:

* implicit variables and arguments,
* undeclared dependencies (dynamic `require`),
* symbolic references and typeglobs,
* dynamic code evaluation (string `eval`),
* unrestricted subprocess execution (shell strings, backticks, pipe opens),
* direct filesystem access outside designated modules (via layer rules),
* direct database access outside the persistence layer (via layer rules),
* functions exceeding defined complexity limits.

These are enforceable development policies, not a formally verified type or
effect system. The difference is honest: a policy catches what it names.

## 6. Architecture

```
WHY  — project objectives, acceptance criteria        (WHY.md)
HOW  — interfaces, dependencies, permissions, contracts (HOW.md + policies/*.json)
         │
   AI coding agent
         │  writes Perl 5
         ├── Agentic::Strict        compile-time: forbidden constructs, pragmas
         ├── Agentic::Contract      runtime: argument and return contracts
         ├── Agentic::Capability    runtime: filesystem, process, network permissions
         ├── Agentic::Architecture  static: policies, metrics, module boundaries
         ├── PPI                    structural analysis
         ├── Test2                  behavioural verification
         └── OS sandbox             runtime isolation
         │
   validated implementation  →  commit permitted only after verification
```

Only WHY and HOW are documentation. Implementation details live in the code.
HOW is backed by executable policies, so the document and the enforcement
cannot drift apart silently: a rule that is enforced is a rule that is written
down, and a rule that is written down can be checked.

## 7. Where to use Perl today

| Application | Suitability |
| --- | --- |
| AI agent orchestration | Excellent |
| Agent job queues | Excellent |
| CLI tools | Excellent |
| DevOps automation | Excellent |
| Log processing | Excellent |
| OSINT data processing | Excellent |
| ETL pipelines | Excellent |
| MCP servers | Good |
| REST API backends | Good |
| Large business applications | Good with strict conventions |
| Neural network training | Poor ecosystem fit |
| GPU inference engines | Poor fit |
| Formally verified systems | Poor fit |

Atomic filesystem operations, process management, job queues, signal handling
and text processing are precisely the domains where Perl excels. The benchmark
tasks (`benchmarks/tasks/01-from-zero`) are a job queue for that reason.

## 8. The unresolved question

Everything above is an argument about *fit*. Whether contemporary LLMs actually
generate and maintain constrained Perl more efficiently than Python or Go is
empirical, and the honest position is that the evidence does not exist yet.

`benchmarks/` is the smallest experiment that produces it: identical
specifications, identical acceptance tests, three conditions, one agent, and
provider-reported token counts.
