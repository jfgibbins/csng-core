#!/usr/bin/env bash
set -euo pipefail

_csng_test_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
bash "$_csng_test_root/tests/initialization.sh"
bash "$_csng_test_root/tests/probe-lifecycle.sh"


# The application lifecycle is not implemented yet; keep this runner scoped
# to the engine initialization and probe lifecycle tests.
