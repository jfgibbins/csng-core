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
source "$CORE_DIR/core/lib/ncurses.func"
ncurses_init
[[ "${_CSNG_NCURSES_ACTIVE:-false}" == true ]]

printf 'before header stdout\n'
ncurses_header "Ncurses test" "Header description"
printf 'after header stdout\n'
printf 'stderr diagnostics\n' >&2
EOF

CORE_DIR="$CORE_DIR" TERM=xterm-256color script -q -e -c "bash '$tmp/child.sh'" "$tmp/typescript" >/dev/null

python3 - "$tmp/typescript" <<'PY'
from pathlib import Path
import sys

capture = Path(sys.argv[1]).read_bytes()
expected = (
    b"before header stdout",
    b"after header stdout",
    b"stderr diagnostics",
    b"Ncurses test",
    b"Header description",
)
missing = [text.decode() for text in expected if text not in capture]
if missing:
    raise SystemExit(f"FAIL ncurses output missing: {', '.join(missing)}")
print("PASS ncurses header, stdout, stderr, and clean shutdown")
PY
