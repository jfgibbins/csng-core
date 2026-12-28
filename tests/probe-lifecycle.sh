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
printf 'Probe lifecycle integration passed\n'
