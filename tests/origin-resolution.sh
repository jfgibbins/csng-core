#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
CSNG_CORE_ROOT="$REPO_ROOT/core"
CSNG_CORE_URL="https://core.invalid"
CSNG_SCRIPTS_URL="https://scripts.invalid"
export CSNG_CORE_ROOT CSNG_CORE_URL CSNG_SCRIPTS_URL
source "$CSNG_CORE_ROOT/build.func"

passed=0
failed=0
check() {
	if [[ "$3" == "$2" ]]; then
		printf 'PASS %s\n' "$1"
		passed=$((passed + 1))
	else
		printf 'FAIL %s: expected <%s>, got <%s>\n' "$1" "$2" "$3" >&2
		failed=$((failed + 1))
	fi
}

tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/core" "$tmp/scripts"
printf 'local-core-content\n' >"$tmp/core/local.txt"
printf 'local-scripts-content\n' >"$tmp/scripts/local.txt"

# Replace only the downloader boundary; this suite performs no network requests.
_csng_download() { printf 'remote:%s\n' "$1"; }

CSNG_CORE_ROOT="$tmp/core"
CSNG_SCRIPTS_ROOT="$tmp/scripts"
check "local core checkout wins" "local-core-content" "$(csng_fetch core core/local.txt)"
check "local scripts checkout wins" "local-scripts-content" "$(csng_fetch scripts local.txt)"

CSNG_CORE_ROOT="$tmp/core"
CSNG_SCRIPTS_ROOT=""
check "URL-only scripts source uses scripts URL" "remote:https://scripts.invalid/remote.txt" "$(csng_fetch scripts remote.txt)"

CSNG_CORE_ROOT=""
CSNG_SCRIPTS_ROOT="$tmp/scripts"
check "URL-only core source uses core URL" "remote:https://core.invalid/core/remote.txt" "$(csng_fetch core core/remote.txt)"

# Mixed origins: local core and remote scripts.
CSNG_CORE_ROOT="$tmp/core"
CSNG_SCRIPTS_ROOT=""
check "mixed origins retain local core" "local-core-content" "$(csng_fetch core core/local.txt)"
check "mixed origins fetch scripts remotely" "remote:https://scripts.invalid/mixed.txt" "$(csng_fetch scripts mixed.txt)"

printf '%s passed, %s failed\n' "$passed" "$failed"
((failed == 0))
