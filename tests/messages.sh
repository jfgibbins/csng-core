#!/usr/bin/env bash
set -euo pipefail

TEST_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CORE_ROOT="$(cd -- "$TEST_ROOT/../core" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

export VERBOSE=yes
export _CS_RUN_LOG="$tmp/messages.log"
export dev_mode=debug

source "$CORE_ROOT/shared/msg.func"
color
formatting
icons

printf '\nMessage type demonstration\n'
printf '%s\n' '==========================='

msg_separator "Message functions"
msg_info "INFO: operation started"
msg_ok "OK: operation completed"
msg_warn "WARN: optional operation was skipped"
msg_error "ERROR: operation failed; execution may continue"
msg_alert "ALERT: immediate attention required"
msg_crit "CRITICAL: critical condition"
msg_notice "NOTICE: significant event"
msg_debug "DEBUG: developer diagnostic" 
msg_custom "◆" "\\e[36m" "CUSTOM: custom message output"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"

printf '\nFATAL: operation terminates the calling process\n'
fatal_status=0
(
	msg_emerg "EMERG: unrecoverable operation failure (demonstration)" 23
) > "$tmp/fatal.out" 2>&1 || fatal_status=$?

cat "$tmp/fatal.out"
[[ "$fatal_status" -eq 23 ]] || {
	printf 'FAIL msg_emerg exit status: expected 23, got %s\n' "$fatal_status" >&2
	exit 1
}

for expected in \
	'[INFO] INFO: operation started' \
	'[OK] OK: operation completed' \
	'[WARN] WARN: optional operation was skipped' \
	'[ERROR] ERROR: operation failed; execution may continue' \
	'CUSTOM: custom message output' \
	'[DEBUG] DEBUG: developer diagnostic' \
	'[ALERT] ALERT: immediate attention required' \
	'[CRITICAL] CRITICAL: critical condition' \
	'[NOTICE] NOTICE: significant event' \
	'Service URL: https://example.com' \
	'[EMERG] EMERG: unrecoverable operation failure'; do
	grep -Fq "$expected" "$_CS_RUN_LOG" || {
		printf 'FAIL expected log entry: %s\n' "$expected" >&2
		exit 1
	}
done

printf '\nPASS all public message functions displayed; msg_emerg exited with status %s\n' "$fatal_status"
