#!/usr/bin/env bash
set -euo pipefail

CORE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/bin"

cat >"$tmp/bin/pveversion" <<'EOF'
#!/usr/bin/env bash
printf 'pve-manager/test\n'
EOF
cat >"$tmp/bin/pvesm" <<'EOF'
#!/usr/bin/env bash
printf 'storage:%s\n' "${*:-all}"
EOF
cat >"$tmp/bin/pveam" <<'EOF'
#!/usr/bin/env bash
sleep 5
printf 'template-catalog\n'
EOF
cat >"$tmp/bin/pvesh" <<'EOF'
#!/usr/bin/env bash
printf 'next-id\n'
EOF
chmod +x "$tmp/bin/"*

[[ "$(id -u)" == 0 ]] || {
	printf 'SKIP probe lifecycle integration requires root\n'
	exit 0
}
bash_path="$(command -v bash)"
command -v timeout >/dev/null 2>&1 || {
	printf 'SKIP probe lifecycle integration requires timeout\n'
	exit 0
}

PATH="$tmp/bin:$PATH"
export PATH
CSNG_CORE_ROOT="$CORE_DIR/core"
export CSNG_CORE_ROOT
_CSNG_PROBE_TIMEOUT=1
export _CSNG_PROBE_TIMEOUT

source "$CORE_DIR/core/build.func"

check() {
	local label="$1" expected="$2" actual="$3"
	[[ "$actual" == "$expected" ]] || {
		printf 'FAIL %s: expected <%s>, got <%s>\n' "$label" "$expected" "$actual" >&2
		exit 1
	}
	printf 'PASS %s\n' "$label"
}

check "probe output is cached" "pve-manager/test" "$(csng_pve_probe_read pveversion)"
check "probe exit status is cached" "0" "$(csng_pve_probe_rc pveversion)"
check "storage probe is cached" "storage:status" "$(csng_pve_storage_status)"
check "timed-out probe is recorded" "timeout" "$(csng_pve_probe_rc pveam)"
check "timed-out probe output is rejected" "fail" "$(csng_pve_probe_read pveam >/dev/null && echo ok || echo fail)"
check "all probe supervisors are reaped" "0" "${#_CSNG_PROBE_PIDS[@]}"
check "probe directory is removed" "yes" "$([[ -z "${_CSNG_PROBE_DIR:-}" ]] && echo yes || echo no)"

# Bootstrap must also work when Proxmox commands are unavailable.
mkdir -p "$tmp/no-pve-bin"
CSNG_CORE_ROOT="$CORE_DIR/core" \
	"$bash_path" -c 'command() { [[ "$1" == "-v" && "$2" == "pveversion" ]] && return 1; builtin command "$@"; }; set -euo pipefail; source "$CSNG_CORE_ROOT/build.func"; [[ ${#_CSNG_PROBE_PIDS[@]} -eq 0 ]]; ! csng_pve_probe_rc pveversion'
printf 'PASS non-Proxmox bootstrap leaves an empty probe map\n'

check "caller EXIT trap is restored" "yes" "$([[ "$(trap -p EXIT)" == *'rm -rf -- "$tmp"'* ]] && echo yes || echo no)"

# Exercise signal cleanup while module loading is still in progress.
mkdir -p "$tmp/slow-core" "$tmp/slow-bin"
cp -a "$CORE_DIR/core/." "$tmp/slow-core/"
cat >"$tmp/slow-core/shared/msg.func" <<'EOF'
printf '%s\n' "$_CSNG_PROBE_DIR" >"$PROBE_DIR_FILE"
touch "$PROBE_STARTED"
while :; do :; done
EOF
for command_name in pveversion pvesm pveam pvesh; do
	cat >"$tmp/slow-bin/$command_name" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$BASHPID" >>"$PROBE_PID_FILE"
sleep 30
EOF
	chmod +x "$tmp/slow-bin/$command_name"
done

export CORE_DIR
export PROBE_DIR_FILE="$tmp/probe-dir"
export PROBE_STARTED="$tmp/probe-started"
export PROBE_PID_FILE="$tmp/probe-pids"
CSNG_CORE_ROOT="$tmp/slow-core" PATH="$tmp/slow-bin:$PATH" _CSNG_PROBE_TIMEOUT=30 \
	bash -c 'source "$CORE_DIR/core/build.func"' &
child_pid=$!
for ((attempt=0; attempt<200; attempt++)); do
	[[ -f "$PROBE_STARTED" && -s "$PROBE_PID_FILE" ]] && break
	sleep 0.05
done
[[ -f "$PROBE_STARTED" && -s "$PROBE_PID_FILE" ]] || {
	printf 'FAIL probe startup marker was not created\n' >&2
	kill "$child_pid" 2>/dev/null || true
	wait "$child_pid" 2>/dev/null || true
	exit 1
}
probe_dir="$(<"$PROBE_DIR_FILE")"
probe_pid="$(head -n1 "$PROBE_PID_FILE")"
kill -TERM "$child_pid"
child_status=0
wait "$child_pid" || child_status=$?
check "SIGTERM exits with signal status" "143" "$child_status"
check "SIGTERM removes probe directory" "yes" "$([[ ! -e "$probe_dir" ]] && echo yes || echo no)"
probe_state="$(ps -o stat= -p "$probe_pid" 2>/dev/null || true)"
check "SIGTERM terminates probe command" "dead" "$([[ -z "$probe_state" || "$probe_state" == Z* ]] && echo dead || echo alive)"


# A module-source failure must also terminate outstanding probes and remove files.
mkdir -p "$tmp/fail-core"
cp -a "$CORE_DIR/core/." "$tmp/fail-core/"
cat >"$tmp/fail-core/shared/msg.func" <<'EOF'
printf '%s\n' "$_CSNG_PROBE_DIR" >"$PROBE_DIR_FILE"
return 17
EOF
: >"$PROBE_DIR_FILE"
: >"$PROBE_PID_FILE"
CSNG_CORE_ROOT="$tmp/fail-core" PATH="$tmp/slow-bin:$PATH" _CSNG_PROBE_TIMEOUT=30 \
	bash -c 'source "$CORE_DIR/core/build.func"' &
child_pid=$!
for ((attempt=0; attempt<200; attempt++)); do
	[[ -s "$PROBE_DIR_FILE" ]] && break
	sleep 0.05
done
[[ -s "$PROBE_DIR_FILE" ]] || {
	printf 'FAIL module failure probe startup marker was not created\n' >&2
	kill "$child_pid" 2>/dev/null || true
	wait "$child_pid" 2>/dev/null || true
	exit 1
}
probe_dir="$(<"$PROBE_DIR_FILE")"
child_status=0
wait "$child_pid" || child_status=$?
check "module load failure is returned" "17" "$child_status"
check "module load failure removes probe directory" "yes" "$([[ ! -e "$probe_dir" ]] && echo yes || echo no)"

printf 'Probe lifecycle integration passed\n'
