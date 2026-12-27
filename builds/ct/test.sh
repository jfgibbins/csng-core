#!/usr/bin/env bash
_csng_root="${CSNG_CORE_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." > /dev/null 2>&1 && pwd -P)}"
source "${_csng_root}/core/build.func" || exit $?
