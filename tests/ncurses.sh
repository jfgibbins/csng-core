#!/usr/bin/env bash
set -euo pipefail

CORE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

for command_name in script python3 infocmp tic; do
	command -v "$command_name" >/dev/null 2>&1 || {
		printf 'SKIP ncurses integration requires %s\n' "$command_name"
		exit 0
	}
done
python3 -c 'import curses' >/dev/null 2>&1 || {
	printf 'SKIP ncurses integration requires Python curses\n'
	exit 0
}

cat >"$tmp/child.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

case "$1" in
	boundary) stty rows 41 cols 100 < /dev/tty ;;
	height-boundary) stty rows 40 cols 101 < /dev/tty ;;
	default) stty rows 41 cols 101 < /dev/tty ;;
	override) stty rows 24 cols 80 < /dev/tty ;;
esac

source "$CORE_DIR/core/lib/ncurses.func"
source "$CORE_DIR/core/lib/message.func"
source "$CORE_DIR/core/core.func"
ncurses_init

case "$1" in
	boundary | height-boundary)
		[[ "${_CSNG_NCURSES_ACTIVE:-false}" == false ]]
		figlet() { printf 'FIGLET[%s]\n' "${@: -1}"; }
		APP="Ignored application"
		APP_DESC="Ignored description"
		header_info "Fallback title" "Regular terminal"
		VERBOSE=no
		is_alpine() { return 1; }
		msg_info "fallback message"
		sleep 0.3
		msg_ok "fallback completion"
		printf 'fallback stderr\n' >&2
		;;
	default | override)
		[[ "${_CSNG_NCURSES_ACTIVE:-false}" == true ]]
		printf 'before header stdout\n'
		figlet() { printf 'FIGLET[%s]\n' "${@: -1}"; }
		APP="Ignored application"
		APP_DESC="Ignored description"
		header_info "Ncurses test" "Header description with enough extra text to wrap across the right-side column while remaining left justified"
		VERBOSE=no
		is_alpine() { return 1; }
		msg_info "spinner message"
		sleep 0.3
		msg_ok "completed message"
		msg_custom "$CREATING" "$GN" "formatted custom message"
		if description; then :; fi
		printf 'stderr diagnostics\n' >&2
		;;
esac
EOF

run_case() {
	local mode="$1" capture="$tmp/$1.typescript"
	shift
	env "$@" CORE_DIR="$CORE_DIR" TERM=xterm-256color \
		script -q -e -c "bash '$tmp/child.sh' '$mode'" "$capture" >/dev/null
	python3 - "$capture" "$mode" <<'PY'
from pathlib import Path
import sys

capture = Path(sys.argv[1]).read_bytes()
mode = sys.argv[2]
expected = {
    "boundary": (
        b"fallback message",
        b"fallback completion",
        b"fallback stderr",
        b"FIGLET[Fallback title]",
        b"Regular terminal",
    ),
    "height-boundary": (
        b"fallback message",
        b"fallback completion",
        b"fallback stderr",
        b"Fallback title",
        b"Regular terminal",
    ),
    "default": (
        b"before header stdout",
        b"FIGLET[Ncurses test]",
        b"Header description",
        b"justified",
        b"spinner message",
        b"completed message",
        b"formatted custom message",
        b"description: command not found",
        b"stderr diagnostics",
        "╦".encode(),
    ),
    "override": (
        b"FIGLET[Ncurses test]",
        b"Header",
        b"description",
        b"justified",
        b"completed message",
        "╦".encode(),
    ),
}[mode]
missing = [text.decode() for text in expected if text not in capture]
if missing:
    raise SystemExit(f"FAIL ncurses {mode} case missing: {', '.join(missing)}")
if mode in ("default", "override") and b"Terminated" in capture:
    raise SystemExit("FAIL ncurses spinner shutdown leaked a Terminated notice")
print(f"PASS ncurses {mode} case")
PY
}

run_case boundary
run_case height-boundary
run_case default
run_case override CSNG_NCURSES_MIN_WIDTH=79 CSNG_NCURSES_MIN_HEIGHT=23
