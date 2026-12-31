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
	unset)
		unset dev_mode debug_mode
		;;
esac

_CSNG_NCURSES_ACTIVE=false
declare -A _CSNG_PREFETCH_ROOTS=()
whiptail() {
	local args="$*"
	[[ "${_CSNG_NCURSES_ACTIVE}" == false ]] || return 91
	printf 'args: %s\n' "$args" >> "$CALLS_FILE"

	case "$args" in
		*"Developer Modes"*)
			[[ "$args" == *" net "* && "$args" == *" verbose "* ]] || return 92
			printf 'developer\n' >> "$CALLS_FILE"
			printf 'net\ntrace\n' >&2
			;;
		*"Debug Sections"*)
			[[ "$args" == *" build "* ]] || return 93
			printf 'debug\n' >> "$CALLS_FILE"
			printf 'build\n' >&2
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

source "$CORE_DIR/core/dev/dev-mode.func"
source "$CORE_DIR/core/dev/debug-mode.func"

case "$1" in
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

for mode in selected configured context unset; do
	calls_file="$tmp/$mode.calls"
	capture="$tmp/$mode.typescript"
	: > "$calls_file"
	if ! env CORE_DIR="$CORE_DIR" CALLS_FILE="$calls_file" CONTEXT_FILE="$tmp/$mode.context" TERM=xterm-256color \
		script -q -e -c "bash '$tmp/child.sh' '$mode'" "$capture" >/dev/null; then
		cat "$capture" >&2
		cat "$calls_file" >&2
		exit 1
	fi
done

printf 'PASS empty developer and debug modes prompt before ncurses\n'
printf 'PASS configured or unset modes do not prompt\n'
