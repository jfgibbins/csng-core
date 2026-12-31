#!/usr/bin/env bash
set -euo pipefail

CORE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

command -v script >/dev/null 2>&1 || {
	printf 'SKIP mode selection integration requires script\n'
	exit 0
}

cat >"$tmp/child.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
test_mode="$1"

case "$1" in
	selected)
		dev_mode=
		debug_mode=
		;;
	configured)
		dev_mode=trace
		debug_mode=build
		;;
	context)
		dev_mode=net
		debug_mode=build
		;;
	configure | configure-cancel | configure-clear)
		dev_mode=trace
		debug_mode=build
		;;
	configure-debug)
		dev_mode=net
		debug_mode=build
		;;
	settings-exit)
		unset dev_mode debug_mode
		;;
	settings-debug)
		dev_mode=net
		debug_mode=build
		;;
	unset)
		unset dev_mode debug_mode
		;;
esac

_CSNG_NCURSES_ACTIVE=false
declare -A _CSNG_PREFETCH_ROOTS=()
color() { :; }
msg_ok() { printf 'message: %s\n' "$*" >> "$CALLS_FILE"; }
exit_script() { printf 'exit_script called\n' >> "$CALLS_FILE"; }
get_app_defaults_path() { printf '/nonexistent/csng-test-app.vars'; }
whiptail() {
	local args="$*"
	[[ "${_CSNG_NCURSES_ACTIVE}" == false ]] || return 91
	printf 'args: %s\n' "$args" >> "$CALLS_FILE"

	case "$args" in
		*"SETTINGS Menu"*)
			[[ "$args" == *"Configure dev mode"* && "$args" == *"Configure debug mode"* ]] || return 95
			case "$test_mode" in
				settings-exit)
					return 1
					;;
				settings-debug)
					if [[ "$(grep -c 'SETTINGS Menu' "$CALLS_FILE")" == 1 ]]; then
						printf '4\n' >&2
					else
						printf '5\n' >&2
					fi
					;;
				*) return 96 ;;
			esac
			;;
		*"Developer Modes"*)
			case "$test_mode" in
				configure)
					[[ "$args" == *"Print executed shell commands ON"* ]] || return 92
					printf 'net\n' >&2
					;;
				configure-cancel)
					return 1
					;;
				configure-clear)
					[[ "$args" == *"Print executed shell commands ON"* ]] || return 92
					;;
				*)
					[[ "$args" == *" net "* && "$args" == *" verbose "* ]] || return 92
					printf 'developer\n' >> "$CALLS_FILE"
					printf 'net\ntrace\n' >&2
					;;
			esac
			;;
		*"Debug Sections"*)
			[[ "$args" == *" build "* ]] || return 93
			if [[ "$test_mode" == configure-debug || "$test_mode" == settings-debug ]]; then
				[[ "$args" == *"Show build initialization diagnostics ON"* ]] || return 93
			else
				printf 'debug\n' >> "$CALLS_FILE"
				printf 'build\n' >&2
			fi
			;;
		*) return 94 ;;
	esac
}

if [[ "$1" == context ]]; then
	_CSNG_LOADED_MODULES=()
	_csng_source_repo_file() {
		case "$2" in
			core/lib/ncurses.func)
				ncurses_init() { _CSNG_NCURSES_ACTIVE=true; }
				;;
			core/dev/dev-mode.func)
				source "$CORE_DIR/core/dev/dev-mode.func"
				dev_mode_context() {
					[[ "${_CSNG_NCURSES_ACTIVE}" == true ]] || return 91
					printf 'dev context routed\n' >&2
				}
				;;
			core/dev/debug-mode.func)
				source "$CORE_DIR/core/dev/debug-mode.func"
				debug_mode_context() {
					[[ "${_CSNG_NCURSES_ACTIVE}" == true ]] || return 92
					printf 'debug context routed\n' >&2
				}
				;;
		esac
	}
	source "$CORE_DIR/core/ui/build-ui.func" 2> "$CONTEXT_FILE"
	[[ "${_CSNG_NCURSES_ACTIVE}" == true ]]
	grep -Fq 'dev context routed' "$CONTEXT_FILE"
	grep -Fq 'debug context routed' "$CONTEXT_FILE"
	exit 0
fi

if [[ "$1" == host-helpers ]]; then
	source "$CORE_DIR/core/core.func"
	pveversion() { printf 'pve-manager/8.4.0/123456\n'; }
	pveam() { printf 'system ubuntu-26.04-standard_26.04-1_amd64.tar.zst\n'; }
	PVEVERSION="N/A"
	[[ "$(_cs_host_version_line)" == "Proxmox VE Version: 8.4.0" ]]
	[[ "$(_pveam_available)" == *"ubuntu-26.04-standard"* ]]
	case "$(uname -m)" in
		x86_64 | amd64) [[ "$(_cs_host_arch)" == amd64 ]] ;;
		aarch64 | arm64) [[ "$(_cs_host_arch)" == arm64 ]] ;;
		*) [[ -n "$(_cs_host_arch)" ]] ;;
	esac
	CSNG_CORE_URL="https://example.invalid/core/dev"
	CSNG_SCRIPTS_URL="https://example.invalid/scripts/main"
	[[ "$(_cs_engine_ref_line)" == "Engine ref: dev" ]]
	[[ "$(_cs_scripts_ref_line)" == "Scripts ref: main" ]]
	exit 0
fi

if [[ "$1" == summary-plain || "$1" == summary-ncurses ]]; then
	source "$CORE_DIR/core/core.func"
	source "$CORE_DIR/core/ui/menu.func"
	_cs_host_version_line() { printf 'Host version'; }
	_cs_engine_ref_line() { :; }
	_cs_scripts_ref_line() { :; }
	_cs_host_arch() { printf 'x86_64'; }
	log_section() { :; }
	log_msg() { :; }
	ncurses_set_value() { printf '%s|%s\n' "$1" "$2" >> "$VALUES_FILE"; }
	_CSNG_NCURSES_ACTIVE=false
	if [[ "$1" == summary-ncurses ]]; then
		_CSNG_NCURSES_ACTIVE=true
	fi
	APP=Sample
	CT_TYPE=1
	CT_ID=100
	var_os=ubuntu
	var_version=26.04
	DISK_SIZE=2
	CORE_COUNT=1
	RAM_SIZE=512
	VERBOSE=no
	KERNEL_VERSION=test
	SESSION_ID=test
	INFO="" BOLD="" DGN="" CL="" OVERRIDE="" YWB="" BGN=""
	CONTAINERID="" OS="" CONTAINERTYPE="" DISKSIZE=""
	CPUCORE="" RAMSIZE="" GPU="" SEARCH="" CREATING="" BL=""
	echo_default
	exit 0
fi

source "$CORE_DIR/core/dev/dev-mode.func"
source "$CORE_DIR/core/dev/debug-mode.func"

case "$1" in
	configure)
		dev_mode_menu
		[[ "$dev_mode" == net ]]
		[[ "${DEV_MODE_NET}" == true && "${DEV_MODE_TRACE}" == false ]]
		[[ "$debug_mode" == build ]]
		;;
	configure-cancel)
		dev_mode_menu
		[[ "$dev_mode" == trace && "${DEV_MODE_TRACE}" == true ]]
		;;
	configure-clear)
		dev_mode_menu
		[[ -z "$dev_mode" && "${DEV_MODE_TRACE}" == false ]]
		;;
	configure-debug)
		debug_mode_menu
		[[ -z "$debug_mode" && "${#_CSNG_DEBUG_MODE_SECTIONS[@]}" == 0 ]]
		;;
	settings-exit)
		unset -f exit_script
		source "$CORE_DIR/core/core.func"
		source "$CORE_DIR/core/ui/menu.func"
		settings_menu
		printf 'SETTINGS_RETURNED\n'
		;;
	settings-debug)
		source "$CORE_DIR/core/ui/menu.func"
		settings_menu
		[[ -z "$debug_mode" && "${#_CSNG_DEBUG_MODE_SECTIONS[@]}" == 0 ]]
		;;
	selected)
		[[ "$dev_mode" == "net,trace" ]]
		[[ "$debug_mode" == "build" ]]
		[[ "${DEV_MODE_NET}" == true && "${DEV_MODE_TRACE}" == true ]]
		[[ "${DEV_MODE_PAUSE}" == false ]]
		[[ "${_CSNG_DEBUG_MODE_SECTIONS[*]}" == build ]]
		_CSNG_NCURSES_ACTIVE=true
		parse_dev_mode
		parse_debug_mode
		[[ "$(wc -l < "$CALLS_FILE")" == 4 ]]
		;;
	configured)
		[[ "$dev_mode" == trace && "$debug_mode" == build ]]
		[[ ! -s "$CALLS_FILE" ]]
		;;
	unset)
		[[ -z "${dev_mode:-}" && -z "${debug_mode:-}" ]]
		[[ ! -s "$CALLS_FILE" ]]
		;;
esac
EOF

for mode in selected configured context unset configure configure-cancel configure-clear configure-debug settings-exit settings-debug summary-plain summary-ncurses host-helpers; do
	calls_file="$tmp/$mode.calls"
	capture="$tmp/$mode.typescript"
	: > "$calls_file"
	: > "$tmp/$mode.values"
	if ! env CORE_DIR="$CORE_DIR" CALLS_FILE="$calls_file" VALUES_FILE="$tmp/$mode.values" \
		CONTEXT_FILE="$tmp/$mode.context" TERM=xterm-256color \
		script -q -e -c "bash '$tmp/child.sh' '$mode'" "$capture" >/dev/null; then
		cat "$capture" >&2
		cat "$calls_file" >&2
		exit 1
	fi
	if [[ "$mode" == settings-exit ]]; then
		[[ "$(grep -c 'SETTINGS Menu' "$calls_file")" == 1 ]]
		if grep -Fq 'SETTINGS_RETURNED' "$capture"; then
			printf 'FAIL settings cancel returned to the caller instead of exiting\n' >&2
			exit 1
		fi
	fi
	if [[ "$mode" == summary-plain ]]; then
		grep -Fq 'Container ID: 100' "$capture"
		grep -Fq 'Operating System: ubuntu (26.04)' "$capture"
	fi
	if [[ "$mode" == summary-ncurses ]]; then
		if grep -Fq 'Container ID: 100' "$capture"; then
			printf 'FAIL ncurses setting summary was written into the main output pane\n' >&2
			exit 1
		fi
		grep -Fq 'CTID|100' "$tmp/$mode.values"
		grep -Fq 'OS|ubuntu (26.04)' "$tmp/$mode.values"
		grep -Fq 'Kernel|test' "$tmp/$mode.values"
		grep -Fq 'Proxmox VE Version' "$tmp/$mode.values"
	fi
done

printf 'PASS empty developer and debug modes prompt before ncurses\n'
printf 'PASS configured or unset modes do not prompt\n'
printf 'PASS configure dev/debug modes and settings Exit Script behavior\n'
printf 'PASS setting summaries remain text outside ncurses and become sidebar values inside ncurses\n'
printf 'PASS host compatibility helpers return architecture, catalog, and source version details\n'
