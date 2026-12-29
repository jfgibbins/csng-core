#!/usr/bin/env bash

# Standalone smoke test for the presentation layer.
# Defines local message functions; does not source or modify message.func.

set -u

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../core/lib/presentation.func
source "$script_dir/../core/lib/presentation.func"

APP_BANNER=$'CSNG CORE\nPRESENTATION TEST'
DESCRIPTION="Message routing smoke test"

msg_output() {
	local type="$1" message="$2" target="${area:-main}"

	case "$target" in
		main)
			presentation_write main "[$type] $message"
			;;
		diagnostics)
			presentation_write diagnostics "[$type] $message"
			;;
		side)
			presentation_side "$type" "$message"
			;;
		*)
			printf 'Unknown message area: %s\n' "$target" >&2
			return 2
			;;
	esac
}

msg_ok()    { msg_output OK "$*"; }
msg_info()  { msg_output INFO "$*"; }
msg_warn()  { msg_output WARN "$*"; }
msg_error() { msg_output ERROR "$*"; }

presentation_init "$APP_BANNER" "$DESCRIPTION" || {
	printf 'Split presentation unavailable; running sequential smoke test.\n'
}

presentation_diagnostics on

area=main msg_info "Main panel: starting smoke test"
area=main msg_ok "Main panel: success message"
area=diagnostics msg_info "Diagnostics panel: diagnostic message"
area=diagnostics msg_warn "Diagnostics panel: warning message"

# The side panel is a key/value display, so this message becomes a labeled entry.
area=side msg_info "Container ID: 404"
area=side msg_ok "Guest type: LXC"

presentation_progress 35 "Smoke test"
sleep 1
presentation_progress 70 "Smoke test"
sleep 1
presentation_progress 100 "Smoke test complete"

if [[ "${_PRES_ACTIVE:-false}" == true ]]; then
	printf '\nPress Enter to close the presentation...'
	read -r _
fi

presentation_close
