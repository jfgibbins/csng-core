#!/usr/bin/env bash
set -euo pipefail

TEST_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CORE_ROOT="$(cd -- "$TEST_ROOT/../core" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

export VERBOSE=yes
export _CS_RUN_LOG="$tmp/messages.log"
: > "$_CS_RUN_LOG"
unset dev_mode debug_mode DEV_MODE_TIMING DEV_MODE_PAUSE

source "$CORE_ROOT/shared/msg.func"
source "$CORE_ROOT/dev-mode.func"
color
formatting
icons

fail() {
	printf 'FAIL %s\n' "$*" >&2
	exit 1
}

assert_log() {
	grep -Fq -- "$1" "$_CS_RUN_LOG" || fail "missing log entry: $1"
}

assert_not_logged() {
	! grep -Fq -- "$1" "$_CS_RUN_LOG" || fail "unexpected log entry: $1"
}

printf '\nMessage function tests\n'
printf '%s\n' '======================'

# Debug output is selected by section, independently of dev_mode.
parse_debug_mode
msg_debug build "suppressed diagnostic"
assert_not_logged "[DEBUG][build] suppressed diagnostic"

debug_mode=build
parse_debug_mode
csng_debug_enabled build || fail "debug_mode=build did not enable build diagnostics"
csng_debug_enabled network && fail "debug_mode=build unexpectedly enabled network diagnostics"
msg_debug build "build diagnostic"
msg_debug network "suppressed network diagnostic"
assert_log "[DEBUG][build] build diagnostic"
assert_not_logged "[DEBUG][network] suppressed network diagnostic"

debug_mode=all
parse_debug_mode
csng_debug_enabled network || fail "debug_mode=all did not enable every section"
msg_debug network "all-sections diagnostic"
assert_log "[DEBUG][network] all-sections diagnostic"

# INFO opens a step; OK closes it.
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[INFO] operation started"
assert_log "[OK] operation completed"

# DEBUG-trap timing is consumed by the normal message formatter.
DEV_MODE_TIMING=true
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +7 ms ${CL}"
timing_output="$(msg_ok "timed completion")"
[[ "$timing_output" == *"[DEV] +7 ms"* ]] || fail "trap timing prefix was not rendered"
[[ "$timing_output" == *"✔️ "* ]] || fail "msg_ok completion icon was missing after timing prefix"
[[ "$timing_output" == *"timed completion"* ]] || fail "msg_ok text was missing after timing prefix"
[[ "$timing_output" != *

# Warning and error terminate the active step display.
msg_info "warning step"
msg_warn "optional operation was skipped"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

msg_info "error step"
msg_error "operation failed; execution may continue"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

# Remaining syslog severity tiers.
msg_alert "immediate attention required"
msg_crit "critical condition"
msg_notice "significant event"
assert_log "[ALERT] immediate attention required"
assert_log "[CRITICAL] critical condition"
assert_log "[NOTICE] significant event"

# Presentation helpers are not severity levels.
msg_custom "◆" '\e[36m' "custom message output"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

# EMERG is fatal and preserves the requested exit status.
fatal_status=0
(
	msg_emerg "unrecoverable operation failure" 23
) > "$tmp/emerg.out" 2>&1 || fatal_status=$?

[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] unrecoverable operation failure"

# Retired names must not be part of the public message API.
declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"
declare -F msg_dev >/dev/null && fail "retired msg_dev function still exists"

printf '\nPASS message lifecycle, severity tiers, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\n'* ]] || fail "timing prefix and msg_ok output were split across lines"
[[ "$timing_output" != *"[DEV] +7 ms"[[:space:]]*"[DEBUG][timing]"* ]] || fail "duplicate timing prefixes were rendered"
assert_log "[OK] timed completion"
unset DEV_MODE_TIMING

# DEBUG-trap timing is rendered with the actual informational message.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
info_timing_output="$(msg_info "timed informational step" 2>&1)"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"

# Warning and error terminate the active step display.
msg_info "warning step"
msg_warn "optional operation was skipped"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

msg_info "error step"
msg_error "operation failed; execution may continue"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

# Remaining syslog severity tiers.
msg_alert "immediate attention required"
msg_crit "critical condition"
msg_notice "significant event"
assert_log "[ALERT] immediate attention required"
assert_log "[CRITICAL] critical condition"
assert_log "[NOTICE] significant event"

# Presentation helpers are not severity levels.
msg_custom "◆" '\e[36m' "custom message output"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

# EMERG is fatal and preserves the requested exit status.
fatal_status=0
(
	msg_emerg "unrecoverable operation failure" 23
) > "$tmp/emerg.out" 2>&1 || fatal_status=$?

[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] unrecoverable operation failure"

# Retired names must not be part of the public message API.
declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"
declare -F msg_dev >/dev/null && fail "retired msg_dev function still exists"

printf '\nPASS message lifecycle, severity tiers, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
