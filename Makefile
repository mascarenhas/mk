TITANC ?= titanc
TITAN_JOBS ?= 2
TEST_ARGS ?=
# Coverage: Titan 0.7 uses built-in relaxed-atomic LLVM line counters.
# COVERAGE_FORMAT lists extra reports (html, lcov, cobertura); COVERAGE_FLAGS
# passes further titanc --coverage options (e.g. --coverage-module).
COVERAGE_FORMAT ?=
COVERAGE_FLAGS ?=
COVERAGE_OPTIONS = --coverage \
	$(foreach format,$(COVERAGE_FORMAT),--coverage-format $(format)) $(COVERAGE_FLAGS)

# The thirteen public logical modules published together in one mk provider
# (build/mk.so + build/mk.a). Keep this list identical to the rockspec roots.
ROOTS ?= mk mk.log mk.router \
	mk.middleware.env mk.middleware.healthcheck mk.middleware.helmet \
	mk.middleware.keyauth mk.middleware.logger mk.middleware.recover \
	mk.middleware.requestid mk.middleware.responsetime \
	mk.middleware.static mk.middleware.timeout

.DELETE_ON_ERROR:
.PHONY: all build tests test coverage coverage-build coverage-run clean

all: build

# titanc --incremental owns freshness, so these targets always delegate to it.
build:
	+$(TITANC) --incremental -j $(TITAN_JOBS) --tree src --output build $(ROOTS)

tests:
	+$(TITANC) --incremental -j $(TITAN_JOBS) --test --tree "src;tests" --test-dir tests --output build --exe build/mk-tests

test: tests
	./build/mk-tests $(TEST_ARGS)

# Instrumented objects, counters, and reports live under build/coverage, so
# ordinary build/ outputs are untouched.
coverage-build:
	+$(TITANC) --incremental -j $(TITAN_JOBS) $(COVERAGE_OPTIONS) \
		--test --tree "src;tests" --test-dir tests --output build/coverage --exe build/coverage/mk-tests

# A passing full run prints the executable-line summary and writes
# build/coverage/.coverage/report/coverage.gcov (plus any requested formats).
# An ambient TITAN_FILTER would silently measure a partial run.
coverage-run:
	env -u TITAN_FILTER ./build/coverage/mk-tests

coverage: coverage-build
	$(MAKE) coverage-run

clean:
	rm -rf build dist
