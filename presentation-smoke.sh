#!/usr/bin/env bash

# Standalone presentation smoke test.
# Uses local message-formatting functions modelled on core/lib/message.func.
# It does not source message.func or alter the production message API.

set -u

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=core/lib/presentation.func
source "$script_dir/core/lib/presentation.func"

APP_BANNER="CSNG CORE TEST"
DESCRIPTION="Presentation and message-formatting smoke test"

# Local equivalents of the formatting setup in message.func.
color() {
	printf -v YW '\\033[33m'
	printf -v GN '\\033[1;92m'
	printf -v RD '\\033[01;31m'
	printf -v BL '\\033[36m'
	printf -v CL '\\033[m'
	printf -v BOLD '\\033[1m'
}

formatting() {
	TAB="  "
}

icons() {
	CM="✔"
	CROSS="✖"
	INFO="💡"
}

color
formatting
icons

# Format first, then send the completed line to the selected presentation area.
# %b interprets the ANSI escape sequences; printf -v keeps output in the buffer
# so the presentation renderer, rather than printf, controls the screen position.
_msg_format() {
	local symbol="$1" color_code="$2" message="$3" formatted
	printf -v formatted '%b%s%b%s%b' "$TAB" "$symbol" "$color_code" "$message" "$CL"
	printf '%s' "$formatted"
}

_msg_dispatch() {
	local symbol="$1" color_code="$2" message="$3"
	local target="${area:-main}" formatted
	formatted="$(_msg_format "$symbol" "$color_code" "$message")"

	case "$target" in
		main)        presentation_write main "$formatted" ;;
		diagnostics) presentation_write diagnostics "$formatted" ;;
		side)
			# Side-panel messages use an explicit key/value pair: "Key: Value".
			local key="${message%%:*}" value="${message#*:}"
			[[ "$key" != "$message" ]] || { key="Message"; value="$message"; }
			presentation_side "$key" "${value# }"
			;;
		*)
			printf 'Unknown message area: %s\\n' "$target" >&2
			return 2
			;;
	esac
}

msg_info()  { _msg_dispatch "$INFO" "$YW" "$*"; }
msg_ok()    { _msg_dispatch "$CM" "$GN" "$*"; }
msg_warn()  { _msg_dispatch "$INFO" "$YW" "$*"; }
msg_error() { _msg_dispatch "$CROSS" "$RD" "$*"; }
msg_notice(){ _msg_dispatch "●" "$BL" "$*"; }

msg_separator() {
	local label="${1:-}" width="${COLUMNS:-100}" line
	[[ "$width" =~ ^[0-9]+$ ]] || width=100
	if [[ -n "$label" ]]; then
		printf -v line '%*s' "$((width - ${#label} - 4))" ''
		line="${line// /─}"
		presentation_write main "── $BOLD$label$CL $line"
	else
		printf -v line '%*s' "$width" ''
		presentation_write main "${line// /─}"
	fi
}

presentation_init "$APP_BANNER" "$DESCRIPTION" || {
	printf 'Split presentation unavailable; running sequential smoke test.\\n'
}
presentation_diagnostics on

area=main msg_separator "Message formatting"
area=main msg_info "Starting presentation smoke test"
area=main msg_ok "Message formatting initialized"
area=main msg_notice "This line uses the notice color and symbol"
area=main msg_warn "This is a warning message"
area=main msg_error "This is an error message example"

area=diagnostics msg_info "DEBUG: selected presentation mode"
area=diagnostics msg_notice "TRACE: formatting with printf -v and %b"
area=diagnostics msg_warn "WARN: diagnostic panel output"

area=side msg_info "Container ID: 404"
area=side msg_info "Guest type: LXC"
area=side msg_info "Operating system: Debian 13"
area=side msg_info "CPU cores: 4"
area=side msg_info "Memory: 4 GiB"

presentation_progress 35 "Preparing"
sleep 1
presentation_progress 70 "Configuring"
sleep 1
presentation_progress 100 "Smoke test complete"

if [[ "${_PRES_ACTIVE:-false}" == true ]]; then
	printf '\\nPress Enter to close the presentation...'
	read -r _
fi

presentation_close
