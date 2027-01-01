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
	interactive | overflow | trace | dev-pause | sidebar | dialog | dialog-session | start-dialog-session | settings-exit) stty rows 41 cols 101 < /dev/tty ;;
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
		expected_width=$((terminal_cols * 3 / 5 - 3))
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
	sidebar)
		[[ "${_CSNG_NCURSES_ACTIVE:-false}" == true ]]
		ncurses_set_value "Stale" "remove"
		ncurses_clear_values
		ncurses_set_value $'\033[31mCTID\033[0m' $'\033[32m100\033[0m' $'\033[1m🆔 Container ID:\033[0m'
		ncurses_set_value "OS" "ubuntu (26.04)" "🖥️ Operating System:"
		ncurses_set_value $'\033[35mANSI key\033[0m' $'\033[36m42\033[0m'
		ncurses_set_value "Type" "Unprivileged" '\033[1m📦 Container Type:\033[0m'
		_csng_summary_item "RAM" "512 MiB" "RAM Size: 512 MiB"
		printf 'sidebar main output retained\n'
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
	dialog)
		[[ "${_CSNG_NCURSES_ACTIVE:-false}" == true ]]
		result=$(whiptail --menu test 3>&1 1>&2 2>&3)
		[[ "$result" == "selected-item" ]]
		if whiptail --yesno cancel; then
			printf 'expected whiptail cancel status\n' >&2
			exit 1
		else
			dialog_status=$?
		fi
		[[ "$dialog_status" == 1 ]]
		[[ "${_CSNG_NCURSES_ACTIVE:-false}" == true ]]
		printf 'dialog transition restored value=%s status=%s\n' "$result" "$dialog_status"
		;;
	dialog-session)
		[[ "${_CSNG_NCURSES_ACTIVE:-false}" == true ]]
		dialog_batch() {
			local result status
			result=$(whiptail --menu test 3>&1 1>&2 2>&3)
			[[ "$result" == "selected-item" ]]
			msg_info "Loading defaults from test/default.vars"
			[[ "${_CSNG_NCURSES_DEFERRED_OUTPUT_TYPES[-1]:-}" == info ]]
			msg_ok "Loaded test default.vars"
			_csng_emit_or_defer "Using User Defaults (default.vars)"
			_csng_emit_or_defer "Creating a Test LXC using the above default settings"
			if whiptail --yesno cancel; then
				return 1
			else
				status=$?
			fi
			[[ "$status" == 1 ]]
		}
		ncurses_dialog_session dialog_batch
		if ! stty -a < /dev/tty | grep -Eq '(^|[;[:space:]])-echo([;[:space:]]|$)'; then
			printf 'ncurses terminal mode was not restored after dialog session\n' >&2
			exit 1
		fi
		printf 'dialog session remained suspended between whiptail calls\n'
		;;
	start-dialog-session)
		source "$CORE_DIR/core/pve/backend.func"
		source "$CORE_DIR/core/ui/menu.func"
		_csng_source_repo_file() { :; }
		pveversion() { :; }
		validate_container_id() { return 0; }
		runtime_script_status_guard() { return 0; }
		_CSNG_CTID_LOCK_DIR="$CSNG_TEST_LOCK_ROOT"
		NEXTID=100
		var_method=normal
		install_script() {
			[[ "${_CSNG_NCURSES_ACTIVE:-false}" == true ]]
			printf 'preflight remains in ncurses\n'
			dialog_batch() {
				[[ "${_CSNG_NCURSES_DIALOG_SESSION:-false}" == true ]]
				local result status
				result=$(whiptail --menu test 3>&1 1>&2 2>&3)
				[[ "$result" == "selected-item" ]]
				nano default.vars
				if whiptail --yesno cancel; then
					return 1
				else
					status=$?
				fi
				[[ "$status" == 1 ]]
			}
			ncurses_dialog_session dialog_batch
		}
		start
		if ! stty -a < /dev/tty | grep -Eq '(^|[;[:space:]])-echo([;[:space:]]|$)'; then
			printf 'start did not resume ncurses after install dialogs\n' >&2
			exit 1
		fi
		printf 'start dialog session complete\n'
		;;
	settings-exit)
		source "$CORE_DIR/core/ui/menu.func"
		get_app_defaults_path() { printf '/nonexistent/csng-test-app.vars'; }
		exit_script() { printf 'SETTINGS_EXIT_CALLED\n' >&2; }
		settings_exit_session() {
			settings_menu
			printf 'SETTINGS_RETURNED\n'
		}
		ncurses_dialog_session settings_exit_session
		printf 'SETTINGS_SESSION_RETURNED\n'
		;;
esac
EOF

mkdir -p "$tmp/bin"
cat >"$tmp/bin/whiptail" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if stty -a < /dev/tty | grep -Eq '(^|[;[:space:]])-echo([;[:space:]]|$)'; then
	printf 'whiptail invoked before ncurses released terminal mode\n' >&2
	exit 92
fi

case "$*" in
	*"SETTINGS Menu"*)
		printf 'FAKE_SETTINGS_CANCEL\n' >&2
		exit 1
		;;
	*--menu*)
		printf 'FAKE_WHIPTAIL_MENU\n'
		printf 'selected-item\n' >&2
		;;
	*--yesno*)
		printf 'FAKE_WHIPTAIL_YESNO\n'
		exit 1
		;;
esac
EOF
cat >"$tmp/bin/nano" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if [[ ! -t 1 || ! -t 2 ]]; then
	printf 'editor did not inherit the real terminal\n' >&2
	exit 93
fi
printf 'FAKE_NANO_EDITOR\n'
EOF
chmod +x "$tmp/bin/whiptail" "$tmp/bin/nano"

run_case() {
	local mode="$1" capture="$tmp/$1.typescript"
	shift
	timeout 30s env CSNG_NCURSES_MIN_WIDTH=100 CSNG_NCURSES_MIN_HEIGHT=40 "$@" \
		CORE_DIR="$CORE_DIR" TERM=xterm-256color \
		script -q -e -c "bash '$tmp/child.sh' '$mode'" "$capture" >/dev/null
	python3 - "$capture" "$mode" <<'PY'
from pathlib import Path
import re
import sys

capture = Path(sys.argv[1]).read_bytes()
mode = sys.argv[2]
search_capture = (
    re.sub(rb"[^ -~]", b"", re.sub(rb"\x1b[()][0-9A-Za-z]|\x1b\[[0-?]*[ -/]*[@-~]", b"", capture))
    if mode == "sidebar" else capture
)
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
    "sidebar": (
        b"Container ID",
        b"100",
        b"Operating System",
        b"ubuntu (26.04)",
        b"ANSI key = 42",
        b"Container Type = Unprivileged",
        b"RAM Size",
        b"512 MiB",
        b"sidebar main output retained",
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
    "dialog": (
        b"FAKE_WHIPTAIL_MENU",
        b"FAKE_WHIPTAIL_YESNO",
        b"dialog transition restored value=selected-item status=1",
    ),
    "dialog-session": (
        b"FAKE_WHIPTAIL_MENU",
        b"FAKE_WHIPTAIL_YESNO",
        b"Loading defaults from test/default.vars",
        b"Loaded test default.vars",
        b"Using User Defaults (default.vars)",
        b"Creating a Test LXC",
        b"dialog session remained suspended between whiptail calls",
    ),
    "start-dialog-session": (
        b"FAKE_WHIPTAIL_MENU",
        b"FAKE_NANO_EDITOR",
        b"FAKE_WHIPTAIL_YESNO",
        b"start dialog session complete",
        b"preflight remains in ncurses",
    ),
    "settings-exit": (
        b"SETTINGS_EXIT_CALLED",
    ),
}[mode]
missing = [text.decode() for text in expected if text not in search_capture]
if missing:
    if mode == "sidebar":
        print(search_capture[-4000:].decode(errors="replace"), file=sys.stderr)
    raise SystemExit(f"FAIL ncurses {mode} case missing: {', '.join(missing)}")
if mode == "settings-exit" and (
    b"SETTINGS_RETURNED" in capture or b"SETTINGS_SESSION_RETURNED" in capture
):
    raise SystemExit("FAIL ncurses Settings Exit Script returned to its caller")
if mode == "settings-exit" and b"did not acknowledge frame_ready" in capture:
    raise SystemExit("FAIL ncurses exit waited for a redraw while the renderer was suspended")
if mode == "sidebar" and b"Stale" in search_capture:
    raise SystemExit("FAIL ncurses sidebar clear retained a stale value")
if mode == "sidebar" and "🆔".encode() not in capture:
    raise SystemExit("FAIL ncurses sidebar discarded icon labels")
if mode == "sidebar" and any(code in search_capture for code in (
    b"[31m", b"[32m", b"[35m", b"[36m", b"[1m", b"[0m", b"\\033"
)):
    raise SystemExit("FAIL ncurses sidebar rendered raw ANSI styling codes")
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
run_case sidebar
run_case dialog "PATH=$tmp/bin:$PATH"
run_case dialog-session "PATH=$tmp/bin:$PATH"
run_case start-dialog-session "PATH=$tmp/bin:$PATH" "CSNG_TEST_LOCK_ROOT=$tmp/locks"
run_case settings-exit "PATH=$tmp/bin:$PATH"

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
