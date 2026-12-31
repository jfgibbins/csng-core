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
	boundary) stty rows 40 cols 100 < /dev/tty ;;
	width-below) stty rows 41 cols 99 < /dev/tty ;;
	height-below) stty rows 39 cols 101 < /dev/tty ;;
	default) stty rows 41 cols 101 < /dev/tty ;;
	override) stty rows 24 cols 80 < /dev/tty ;;
	interactive | overflow | trace | dev-pause) stty rows 41 cols 101 < /dev/tty ;;
esac

source "$CORE_DIR/core/lib/ncurses.func"
source "$CORE_DIR/core/lib/message.func"
source "$CORE_DIR/core/core.func"
[[ "$1" != trace ]] || DEV_MODE_TRACE=true
ncurses_init

case "$1" in
	width-below | height-below)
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
	boundary | default | override)
		[[ "${_CSNG_NCURSES_ACTIVE:-false}" == true ]]
		printf 'before header stdout\n'
		figlet() { printf 'FIGLET[%s]\n' "${@: -1}"; }
		APP="Ignored application"
		APP_DESC="Ignored description"
		if [[ "$1" == boundary ]]; then
			header_info "Ncurses test" $'Certificate Authority Management\nFirst line\nSecond line\nThird line'
		else
			header_info "Ncurses test" "Header description with enough extra text to wrap across the right-side column while remaining left justified"
		fi
		VERBOSE=no
		is_alpine() { return 1; }
		msg_info "spinner message"
		sleep 0.3
		msg_ok "completed message"
		msg_custom "$CREATING" "$GN" "formatted custom message"
		read -r terminal_rows terminal_cols < <(stty size < /dev/tty)
		expected_width=$((terminal_cols * 3 / 4 - 3))
		[[ "$(ncurses_main_content_width)" == "$expected_width" ]]
		msg_separator "Main pane separator sample"
		printf 'stderr diagnostics\n' >&2
		;;
	interactive)
		[[ "${_CSNG_NCURSES_ACTIVE:-false}" == true ]]
		msg_pause
		msg_input "Name: " name
		msg_secret "Secret: " secret
		msg_pause "Review input"
		[[ "$name" == "Ada Lovelace" && "$secret" == "s3cr3t" ]]
		printf 'visible=%s\n' "$name"
		;;
	overflow)
		[[ "${_CSNG_NCURSES_ACTIVE:-false}" == true ]]
		for ((i = 1; i <= 60; i++)); do
			printf 'main line %02d\n' "$i"
		done
		for ((i = 1; i <= 30; i++)); do
			printf 'diagnostic line %02d\n' "$i" >&2
		done
		sleep 0.3
		printf 'overflow child completed\n'
		;;
	trace)
		[[ "${_CSNG_NCURSES_ACTIVE:-false}" == false ]]
		set -x
		for ((i = 1; i <= 500; i++)); do
			printf 'trace payload %04d\n' "$i"
		done
		set +x
		sleep 0.3
		printf 'trace child completed\n'
		;;
	dev-pause)
		[[ "${_CSNG_NCURSES_ACTIVE:-false}" == true ]]
		DEV_MODE_PAUSE=true
		VERBOSE=yes
		is_alpine() { return 1; }
		msg_info "Developer pause test"
		printf 'developer pause resumed\n'
		;;
esac
EOF

run_case() {
	local mode="$1" capture="$tmp/$1.typescript"
	shift
	timeout 30s env CSNG_NCURSES_MIN_WIDTH=100 CSNG_NCURSES_MIN_HEIGHT=40 "$@" \
		CORE_DIR="$CORE_DIR" TERM=xterm-256color \
		script -q -e -c "bash '$tmp/child.sh' '$mode'" "$capture" >/dev/null
	python3 - "$capture" "$mode" <<'PY'
from pathlib import Path
import sys

capture = Path(sys.argv[1]).read_bytes()
mode = sys.argv[2]
expected = {
    "width-below": (
        b"fallback message",
        b"fallback completion",
        b"fallback stderr",
        b"FIGLET[Fallback title]",
        b"Regular terminal",
    ),
    "height-below": (
        b"fallback message",
        b"fallback completion",
        b"fallback stderr",
        b"Fallback title",
        b"Regular terminal",
    ),
    "boundary": (
        b"before header stdout",
        b"FIGLET[Ncurses test]",
        b"Certificate Authority",
        b"Management",
        b"First line",
        b"Second line",
        b"Third line",
        b"spinner message",
        b"completed message",
        b"formatted custom message",
        b"Main pane separator sample",
        b"stderr diagnostics",
        "╦".encode(),
    ),
    "default": (
        b"before header stdout",
        b"FIGLET[Ncurses test]",
        b"Header description",
        b"justified",
        b"spinner message",
        b"completed message",
        b"formatted custom message",
        b"Main pane separator sample",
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
    "trace": (
        b"CSNG ncurses display disabled for dev_mode=trace",
        b"trace payload",
        b"trace child completed",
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

run_case width-below
run_case height-below
run_case boundary
run_case default
run_case override CSNG_NCURSES_MIN_WIDTH=79 CSNG_NCURSES_MIN_HEIGHT=23
run_case trace

run_interactive_case() {
	local capture="$tmp/interactive.typescript"
	{
		sleep 0.5
		printf '\r'
		sleep 0.3
		printf 'Ada Lovelace\r\r'
		sleep 0.3
		printf 's3cr3t\r'
		sleep 0.3
		printf '\r'
	} | timeout 15s env CSNG_NCURSES_MIN_WIDTH=100 CSNG_NCURSES_MIN_HEIGHT=40 \
		CORE_DIR="$CORE_DIR" TERM=xterm-256color \
		script -q -e -c "bash '$tmp/child.sh' interactive" "$capture" >/dev/null
	python3 - "$capture" <<'PY'
from pathlib import Path
import sys

capture = Path(sys.argv[1]).read_bytes()
for text in (b"Name:", b"Secret:", b"Ada Lovelace", b"Review input",
             b"Press any key to continue", b"Navigation: Tab switches panes",
             b"visible=Ada Lovelace"):
    if text not in capture:
        raise SystemExit(f"FAIL ncurses interactive case missing: {text.decode()}")
if b"s3cr3t" in capture:
    raise SystemExit("FAIL ncurses secret input was echoed")
print("PASS ncurses interactive input, secret, and pause")
PY
}

run_dev_pause_case() {
	local capture="$tmp/dev-pause.typescript"
	{
		sleep 0.5
		printf '\r'
	} | timeout 15s env CSNG_NCURSES_MIN_WIDTH=100 CSNG_NCURSES_MIN_HEIGHT=40 \
		CORE_DIR="$CORE_DIR" TERM=xterm-256color \
		script -q -e -c "bash '$tmp/child.sh' dev-pause" "$capture" >/dev/null
	python3 - "$capture" <<'PY'
from pathlib import Path
import re
import sys

capture = Path(sys.argv[1]).read_bytes()
plain = re.sub(rb"\x1b\[[0-?]*[ -/]*[@-~]", b"", capture)
for text in (b"Developer pause test", b"[PAUSE]", b"Press Enter to continue",
             b"developer pause resumed"):
    if text not in plain:
        raise SystemExit(f"FAIL ncurses developer pause missing: {text.decode()}")
print("PASS ncurses developer-mode pause resumes on Enter")
PY
}

run_overflow_case() {
	local capture="$tmp/overflow.typescript"
	{
		sleep 6
		printf '\033[5~\t\033[5~\r'
	} | env CSNG_NCURSES_MIN_WIDTH=100 CSNG_NCURSES_MIN_HEIGHT=40 \
		CORE_DIR="$CORE_DIR" TERM=xterm-256color \
		script -q -e -c "bash '$tmp/child.sh' overflow" "$capture" >/dev/null
	python3 - "$capture" <<'PY'
from pathlib import Path
import sys

capture = Path(sys.argv[1]).read_bytes()
for text in (b"main line 60", b"diagnostic line 30", b"overflow child completed",
             b"Output exceeded the visible pane height", "█".encode()):
    if text not in capture:
        raise SystemExit(f"FAIL ncurses overflow review missing: {text.decode()}")
print("PASS ncurses main/diagnostic scrollbars and exit review pause")
PY
}

run_interactive_case
run_dev_pause_case
run_overflow_case
