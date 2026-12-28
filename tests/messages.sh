#!/usr/bin/env bash
set -euo pipefail

TEST_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CORE_ROOT="$(cd -- "$TEST_ROOT/../core" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

export VERBOSE=yes
export _CS_RUN_LOG="$tmp/messages.log"

source "$CORE_ROOT/shared/msg.func"
color
formatting
icons

printf '\nMessage type demonstration\n'
printf '%s\n' '==========================='

msg_info "INFO: operation started"
printf '\n'
msg_ok "OK: operation completed"
msg_warn "WARN: optional operation was skipped"
msg_error "ERROR: operation failed; execution may continue"

printf '\nFATAL: operation terminates the calling process\n'
fatal_status=0
(
	msg_fatal "FATAL: unrecoverable operation failure (demonstration)" 23
) >"$tmp/fatal.out" 2>&1 || fatal_status=$?

cat "$tmp/fatal.out"
[[ "$fatal_status" -eq 23 ]] || {
	printf 'FAIL msg_fatal exit status: expected 23, got %s\n' "$fatal_status" >&2
	exit 1
}

grep -q '\[FATAL\] FATAL: unrecoverable operation failure' "$_CS_RUN_LOG" || {
	printf 'FAIL fatal message was not logged with FATAL severity\n' >&2
	exit 1
}

printf '\nPASS all message types displayed; msg_fatal exited with status %s\n' "$fatal_status"
