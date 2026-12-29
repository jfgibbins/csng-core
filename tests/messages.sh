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

source "$CORE_ROOT/lib/message.func"
source "$CORE_ROOT/dev/debug-mode.func"

fail() { printf 'FAIL %s\n' "$*" >&2; exit 1; }
assert_log() { grep -Fq -- "$1" "$_CS_RUN_LOG" || fail "missing log entry: $1"; }
assert_not_logged() { ! grep -Fq -- "$1" "$_CS_RUN_LOG" || fail "unexpected log entry: $1"; }

printf '\nMessage function tests\n'
printf '%s\n' '======================'

# Run the interactive helpers in the user's terminal so input can be entered
# directly and password echo can be checked visually.
export CORE_ROOT
cat > "$tmp/input-test.sh" <<'EOF'
#!/usr/bin/env bash
source "$CORE_ROOT/lib/message.func"
msg_input "Input: " input_value
printf '\ninput=%s\n' "$input_value"
msg_password "Password: " password_value
printf '\npassword=%s\n' "$password_value"
msg_pause
printf 'pause=done\n'
EOF
bash "$tmp/input-test.sh"
# CS color names retain their original values.
[[ "$YW" == $'\033[33m' ]] || fail "CS yellow changed"
[[ "$YWB" == $'\033[93m' ]] || fail "CS bright yellow changed"
[[ "$BL" == $'\033[36m' ]] || fail "CS cyan changed"
[[ "$RD" == $'\033[01;31m' ]] || fail "CS bold red changed"
[[ "$ORG" == $'\033[38;5;208m' ]] || fail "CS orange changed"
[[ "$BGN" == $'\033[4;92m' ]] || fail "CS underlined bright green changed"
[[ "$GN" == $'\033[1;92m' ]] || fail "CS bold bright green changed"
[[ "$DGN" == $'\033[32m' ]] || fail "CS dark green changed"
[[ "$CL" == $'\033[m' ]] || fail "CS color reset changed"

# Every additional color has a color name, and each syslog level maps to it.
[[ "$MAG" == $'\033[1;35m' ]] || fail "MAG is not bold bright magenta"
[[ "$RDB" == $'\033[1;31m' ]] || fail "RDB is not bold bright red"
[[ "$EMG" == "$MAG" ]] || fail "EMERG does not use MAG"
[[ "$ALT" == "$RDB" ]] || fail "ALERT does not use RDB"
[[ "$CRT" == "$ORG" ]] || fail "CRITICAL does not use ORG"
[[ "$ERR" == "$RD" ]] || fail "ERROR does not use RD"
[[ "$WARN" == "$YWB" ]] || fail "WARNING does not use YWB"
[[ "$NTC" == "$BL" ]] || fail "NOTICE does not use BL"
[[ "$INF" == "$YW" ]] || fail "INFO does not use YW"
[[ "$DBG" == "$YWB" ]] || fail "DEBUG does not use YWB"

# Developer mode overrides the presentation greens, then restores defaults.
dev_mode=1
color
[[ "$BGN" == $'\033[4;91m' ]] || fail "developer BGN override missing"
[[ "$GN" == $'\033[1;91m' ]] || fail "developer GN override missing"
[[ "$DGN" == $'\033[31m' ]] || fail "developer DGN override missing"
unset dev_mode
color
[[ "$BGN" == $'\033[4;92m' ]] || fail "BGN did not restore after developer mode"
[[ "$GN" == $'\033[1;92m' ]] || fail "GN did not restore after developer mode"
[[ "$DGN" == $'\033[32m' ]] || fail "DGN did not restore after developer mode"

# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "$DBG" "$tmp/debug.out" || fail "msg_debug did not use DBG"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[33m' ]] || fail "CS yellow changed"
[[ "$YWB" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[93m' ]] || fail "CS bright yellow changed"
[[ "$BL" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[36m' ]] || fail "CS cyan changed"
[[ "$RD" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[01;31m' ]] || fail "CS bold red changed"
[[ "$ORG" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[38;5;208m' ]] || fail "CS orange changed"
[[ "$BGN" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[4;92m' ]] || fail "CS underlined bright green changed"
[[ "$GN" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[1;92m' ]] || fail "CS bold bright green changed"
[[ "$DGN" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[32m' ]] || fail "CS dark green changed"
[[ "$CL" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[m' ]] || fail "CS color reset changed"

# Every additional color has a color name, and each syslog level maps to it.
[[ "$MAG" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[1;35m' ]] || fail "MAG is not bold bright magenta"
[[ "$RDB" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[1;31m' ]] || fail "RDB is not bold bright red"
[[ "$EMG" == "$MAG" ]] || fail "EMERG does not use MAG"
[[ "$ALT" == "$RDB" ]] || fail "ALERT does not use RDB"
[[ "$CRT" == "$ORG" ]] || fail "CRITICAL does not use ORG"
[[ "$ERR" == "$RD" ]] || fail "ERROR does not use RD"
[[ "$WARN" == "$YWB" ]] || fail "WARNING does not use YWB"
[[ "$NTC" == "$BL" ]] || fail "NOTICE does not use BL"
[[ "$INF" == "$YW" ]] || fail "INFO does not use YW"
[[ "$DBG" == "$YWB" ]] || fail "DEBUG does not use YWB"

# Developer mode overrides the presentation greens, then restores defaults.
dev_mode=1
color
[[ "$BGN" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[4;91m' ]] || fail "developer BGN override missing"
[[ "$GN" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[1;91m' ]] || fail "developer GN override missing"
[[ "$DGN" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[31m' ]] || fail "developer DGN override missing"
unset dev_mode
color
[[ "$BGN" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[4;92m' ]] || fail "BGN did not restore after developer mode"
[[ "$GN" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[1;92m' ]] || fail "GN did not restore after developer mode"
[[ "$DGN" == 
# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
\033[32m' ]] || fail "DGN did not restore after developer mode"

# Debug output is selected by section.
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

# msg_info progress presentation is written to stdout. Stderr is not
# constrained here because terminal-control helpers may write diagnostics.
_CSNG_TIMING_PREFIX="${SEARCH}${YWB}[DEV] +9 ms ${CL}"
msg_info "timed informational step" > "$tmp/info.stdout" 2> "$tmp/info.stderr"
info_timing_output="$(<"$tmp/info.stdout")"
[[ -n "$info_timing_output" ]] || fail "msg_info did not write progress output to stdout"
[[ "$info_timing_output" == *"[DEV] +9 ms"* ]] || fail "development timing prefix was not rendered with msg_info"
[[ "$info_timing_output" == *"⏳"* ]] || fail "msg_info hourglass was missing after timing prefix"
[[ "$info_timing_output" == *"timed informational step"* ]] || fail "msg_info text was missing after timing prefix"
[[ "$info_timing_output" != *"[DEBUG]"* && "$info_timing_output" != *"[timing]"* ]] || fail "development timing used debug/timing labels"
# Clear the test prefix before checking severity output routing.
unset _CSNG_TIMING_PREFIX
_MSG_BLOCKS=()
msg_warn "stdout severity routing check" > "$tmp/severity.stdout" 2> "$tmp/severity.stderr"
grep -Fq -- "[WARN] stdout severity routing check" "$tmp/severity.stdout" || fail "msg_warn did not print its [WARN] label to stdout"
[[ ! -s "$tmp/severity.stderr" ]] || fail "severity message was written to stderr"

printf '\nSyslog severity messages (highest to lowest)\n'

printf '\nEMERG\n'
fatal_status=0
( msg_emerg "unrecoverable operation failure" 23 ) > "$tmp/emerg.out" 2>&1 || fatal_status=$?
cat "$tmp/emerg.out"
grep -Fq -- "$EMG" "$tmp/emerg.out" || fail "msg_emerg did not use EMG"
[[ "$fatal_status" -eq 23 ]] || fail "msg_emerg exit status: expected 23, got $fatal_status"
assert_log "[EMERG] [FATAL] unrecoverable operation failure"

printf '\nALERT\n'
CS_ERROR_MSG=""
_EH_REPORTING=""
msg_alert "immediate attention required" > "$tmp/alert.out" 2>&1
cat "$tmp/alert.out"
grep -Fq -- "$ALT" "$tmp/alert.out" || fail "msg_alert did not use ALT"
grep -Fq -- "[ALERT] immediate attention required" "$tmp/alert.out" || fail "msg_alert did not print its [ALERT] label"
[[ "$CS_ERROR_MSG" == "immediate attention required" ]] || fail "msg_alert did not set CS_ERROR_MSG"
assert_log "[ALERT] [ALERT] immediate attention required"

printf '\nCRITICAL\n'
CS_ERROR_MSG=""
msg_crit "critical condition" > "$tmp/crit.out" 2>&1
cat "$tmp/crit.out"
grep -Fq -- "$CRT" "$tmp/crit.out" || fail "msg_crit did not use CRT"
grep -Fq -- "[CRITICAL] critical condition" "$tmp/crit.out" || fail "msg_crit did not print its [CRITICAL] label"
[[ "$CS_ERROR_MSG" == "critical condition" ]] || fail "msg_crit did not set CS_ERROR_MSG"
assert_log "[CRITICAL] [CRIT] critical condition"

printf '\nERROR\n'
CS_ERROR_MSG=""
_MSG_BLOCKS=("error step")
msg_error "operation failed; execution may continue" > "$tmp/error.out"
cat "$tmp/error.out"
grep -Fq -- "[ERROR] operation failed; execution may continue" "$tmp/error.out" || fail "msg_error did not print its [ERROR] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_error did not clear the active message block"
[[ "$CS_ERROR_MSG" == "operation failed; execution may continue" ]] || fail "msg_error did not set CS_ERROR_MSG"
assert_log "[ERROR] operation failed; execution may continue"

printf '\nWARN\n'
_MSG_BLOCKS=("warning step")
msg_warn "optional operation was skipped" > "$tmp/warn.out"
cat "$tmp/warn.out"
grep -Fq -- "[WARN] optional operation was skipped" "$tmp/warn.out" || fail "msg_warn did not print its [WARN] label"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_warn did not clear the active message block"
assert_log "[WARN] optional operation was skipped"

printf '\nNOTICE\n'
notice_output="$(msg_notice "significant event" 2>&1)"
printf '%s\n' "$notice_output"
[[ "$notice_output" == *"$NTC"* ]] || fail "msg_notice did not use NTC"
[[ "$notice_output" == *"[NOTICE] significant event"* ]] || fail "msg_notice did not print its [NOTICE] label"
assert_log "[NOTICE] significant event"

printf '\nINFO\n'
msg_info "operation started"
[[ ${#_MSG_BLOCKS[@]} -eq 1 ]] || fail "msg_info did not open a message block"
assert_log "[INFO] operation started"

printf '\nDEBUG (INFO step remains active and resumes afterward)\n'
msg_debug network "diagnostic detail" > "$tmp/debug.out" 2>&1
cat "$tmp/debug.out"
grep -Fq -- "[DEBUG][network] diagnostic detail" "$tmp/debug.out" || fail "msg_debug output was not displayed"
grep -Fq -- "⏳" "$tmp/debug.out" || fail "msg_debug did not resume the active INFO spinner"
grep -Fq -- "operation started" "$tmp/debug.out" || fail "resumed INFO spinner did not retain its original message"
[[ ${#_MSG_BLOCKS[@]} -eq 1 && "${_MSG_BLOCKS[0]}" == "operation started" ]] || fail "msg_debug did not preserve the active INFO message block"
assert_log "[DEBUG][network] diagnostic detail"

printf '\nOK\n'
msg_ok "operation completed"
[[ ${#_MSG_BLOCKS[@]} -eq 0 ]] || fail "msg_ok did not close the message block"
assert_log "[OK] operation completed"

declare -F msg_fatal >/dev/null && fail "retired msg_fatal function still exists"

# Presentation helpers are not severity levels.
printf '\nPresentation helpers\n'
custom_output="$(msg_custom "◆" '\e[36m' "custom message output" 2>&1)"
printf '%s\n' "$custom_output"
grep -Fq $'\033[36m' <<< "$custom_output" || fail "msg_custom did not interpret the cyan ANSI escape"
! grep -Fq '\e[36m' <<< "$custom_output" || fail "msg_custom printed the ANSI escape literally"
msg_url "🌐" "Service URL" "https://example.com"
msg_separator "End of message examples"
assert_log "custom message output"
assert_log "Service URL: https://example.com"
assert_not_logged "[CUSTOM]"

printf '\nPASS message lifecycle, interactive input helpers, severity colors, developer gating, timing formatting, presentation helpers, and EMERG exit status (%s)\n' "$fatal_status"
