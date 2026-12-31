#!/usr/bin/env bash
set -euo pipefail

CORE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
CSNG_CORE_ROOT="$CORE_DIR/core"
export CSNG_CORE_ROOT

tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

source "$CORE_DIR/core/build.func"

unset debug_mode dev_mode
_csng_build_report_failure "test" >"$tmp/no-mode" 2>&1
[[ ! -s "$tmp/no-mode" ]]

debug_mode=BUILD
_csng_build_report_failure "test" >"$tmp/build-mode" 2>&1
grep -Fq 'Initialization:    incomplete (test)' "$tmp/build-mode"
grep -Fq 'Dev modes:         <none>' "$tmp/build-mode"

unset debug_mode
dev_mode=trace
_csng_build_report_failure "test" >"$tmp/dev-only" 2>&1
[[ ! -s "$tmp/dev-only" ]]

printf 'PASS build report handles unset and configured modes under nounset\n'
