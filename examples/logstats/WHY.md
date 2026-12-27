# WHY — logstats

## Business goal

Give an operator a one-command summary of an nginx access log: bytes served,
requests per status class, and the three most requested paths.

## Acceptance criteria

1. `logstats <logfile>` prints a JSON object on stdout containing `total`,
   `bytes` and `by_class` (`2xx`, `3xx`, `4xx`, `5xx`) and `top_paths`.
2. A malformed line aborts with a non-zero exit status and a message naming the
   line number.
3. The tool may only read files under the directory given with `--root`
   (default: current directory).
4. Adding a new statistic must not require touching the CLI module.
