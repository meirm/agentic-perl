PERL ?= perl
PROVE ?= prove
LIB  := lib
POLICY ?= self
PATHS ?= .

.PHONY: test lint check demo example-test example-lint bench-dry clean help

help:
	@echo "make test          run the module test suite"
	@echo "make lint          check the whole repository against policies/$(POLICY).json"
	@echo "make check         lint + tests (the verification gate)"
	@echo "make demo          run the example application on its sample log"
	@echo "make example-test  run the example application's own test suite"
	@echo "make bench-dry     re-record the reference-solution benchmark dry run"
	@echo "make clean         remove benchmark workspaces and temporary files"

test:
	$(PROVE) -l t

lint:
	$(PERL) -I$(LIB) bin/agentic-perl-lint --policy $(POLICY) --root . $(PATHS)

check:
	$(PERL) -I$(LIB) bin/agentic-check --policy $(POLICY) --root . --tests t

demo:
	PERL5LIB=$(LIB) $(PERL) examples/logstats/bin/logstats --root examples/logstats data/sample.log

example-test:
	cd examples/logstats && PERL5LIB=../../$(LIB) $(PROVE) -l t

example-lint:
	cd examples/logstats && PERL5LIB=../../$(LIB) ../../bin/agentic-perl-lint --policy policies/logstats.json --root . lib bin t

bench-dry:
	./benchmarks/harness/bench.pl --task 01-from-zero --condition agentic \
		--fixture benchmarks/tasks/01-from-zero/solutions/perl-agentic \
		--out /tmp/bench-dry.jsonl

clean:
	rm -rf benchmarks/work
	find . -name '*.tmp' -delete
	find . -name '.agentic-tmp-*' -delete
