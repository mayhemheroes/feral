#!/usr/bin/env bash
#
# mayhem/build.sh — build the Feral interpreter fuzz targets + the test-suite runner.
#
#   build/fuzz_feral           sanitized + libFuzzer           -> target `feral`
#                              (in-process harness over lex::tokenize + ast::parse)
#   build/fuzz_split           sanitized + libFuzzer           -> target `split`
#                              (in-process harness over fer::utils::stringDelim)
#   fuzz_feral-standalone      sanitized, run-once driver      -> repro artifact for `feral`
#   fuzz_split-standalone      sanitized, run-once driver      -> repro artifact for `split`
#   build-test/bin/feral       normal Release flags            -> clean interpreter for test.sh
#
# The `feral` target was originally a raw file-input CLI (`/feral @@`) that read 0 edges — Mayhem
# could not derive coverage from the un-harnessed interpreter (its authoritative run failed dynamic
# analysis with 0 tests). Per the porting guidance it is converted to an in-process libFuzzer harness
# (mayhem/fuzz_feral.cpp) over the SAME front-end code path (lexer + parser). No network, no upstream
# edits. libferal is built with -fsanitize=fuzzer-no-link so both harnesses get SanitizerCoverage.
set -euo pipefail

[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}"
: "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS

cd "${SRC:-/mayhem}"

# -march=native is baked by upstream CMake unless disabled — Mayhem's fuzzing host may not share
# the build host's ISA, so disable it for a portable image.
export DISABLE_MARCH_NATIVE=1

# 1) Sanitized + coverage-instrumented interpreter (the `feral` target + the lib for `split`).
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$CC" -DCMAKE_CXX_COMPILER="$CXX" \
  -DCMAKE_C_FLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link" \
  -DCMAKE_CXX_FLAGS="$SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link"
cmake --build build -j"$MAYHEM_JOBS"

# 2) libFuzzer harnesses (`feral` = lexer+parser, `split` = stringDelim) + standalone reproducers,
#    each linked against the sanitized libferal.
# Standalone driver must be compiled as C first so its LLVMFuzzerTestOneInput ref keeps C linkage.
# shellcheck disable=SC2086
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "${STANDALONE_FUZZ_MAIN:-/opt/mayhem/StandaloneFuzzTargetMain.c}" -o /tmp/standalone_main.o

for h in feral split; do
  # shellcheck disable=SC2086
  $CXX -std=c++20 $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE -I include \
    mayhem/fuzz_$h.cpp -L build/lib -lferal -Wl,-rpath,'$ORIGIN/lib' -o build/fuzz_$h
  # shellcheck disable=SC2086
  $CXX -std=c++20 $SANITIZER_FLAGS $DEBUG_FLAGS -I include \
    mayhem/fuzz_$h.cpp /tmp/standalone_main.o -L build/lib -lferal -Wl,-rpath,'$ORIGIN/build/lib' \
    -o "$SRC"/fuzz_$h-standalone
done

# 3) Clean interpreter for the functional test suite (normal flags, no sanitizer/coverage) so
#    mayhem/test.sh is an honest oracle and never false-fails on benign UB.
# shellcheck disable=SC2086
cmake -S . -B build-test -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$CC" -DCMAKE_CXX_COMPILER="$CXX" \
  -DCMAKE_C_FLAGS="$COVERAGE_FLAGS" -DCMAKE_CXX_FLAGS="$COVERAGE_FLAGS"
cmake --build build-test -j"$MAYHEM_JOBS"

echo "build.sh: built build/fuzz_feral, build/fuzz_split, fuzz_{feral,split}-standalone, build-test/bin/feral"
