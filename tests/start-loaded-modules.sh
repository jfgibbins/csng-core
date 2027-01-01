#!/usr/bin/env bash
set -euo pipefail

CORE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../core" && pwd)"
CSNG_CORE_ROOT="$CORE_DIR"
export CSNG_CORE_ROOT
source "$CORE_DIR/build.func"

required_functions=(
	shell_check
	root_check
	pve_check
	ensure_whiptail
	arch_check
	arm64_notice
	ssh_check
	maxkeys_check
	storage_content_check
	diagnostics_check
	runtime_script_status_guard
	run_preflight
	prepare_container
	reserve_ctid
)

for function_name in "${required_functions[@]}"; do
	declare -F "$function_name" >/dev/null || {
		printf 'FAIL start helper was not loaded: %s\n' "$function_name" >&2
		exit 1
	}
done

printf 'PASS bootstrap loads all start-path functions\n'
