#!/usr/bin/env bash
set -euo pipefail

CORE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "$CORE_DIR/core/runtime.func"
source "$CORE_DIR/core/pve/lxc.func"

passed=0
failed=0

check() {
	if [[ "$3" == "$2" ]]; then
		printf 'PASS %s\n' "$1"
		passed=$((passed + 1))
	else
		printf 'FAIL %s: expected <%s>, got <%s>\n' "$1" "$2" "$3" >&2
		failed=$((failed + 1))
	fi
}

_CSNG_PROBE_DIR="$(mktemp -d)"
trap 'rm -rf -- "$_CSNG_PROBE_DIR"' EXIT
printf 'pve-manager/9.3.1\n' >"$_CSNG_PROBE_DIR/pveversion.out"
printf '0\n' >"$_CSNG_PROBE_DIR/pveversion.rc"
printf 'partial\n' >"$_CSNG_PROBE_DIR/pveam.out"
printf '2\n' >"$_CSNG_PROBE_DIR/pveam.rc"
printf 'probe-storage\n' >"$_CSNG_PROBE_DIR/pvesm.out"
printf '0\n' >"$_CSNG_PROBE_DIR/pvesm.rc"
printf 'probe-rootdir\n' >"$_CSNG_PROBE_DIR/pvesm_rootdir.out"
printf '0\n' >"$_CSNG_PROBE_DIR/pvesm_rootdir.rc"
_csng_probe_collect

check "completed probe output is returned" "pve-manager/9.3.1" "$(csng_pve_probe_read pveversion)"
check "failed probe output is rejected" "fail" "$(csng_pve_probe_read pveam >/dev/null && echo ok || echo fail)"
check "probe exit status is available" "2" "$(csng_pve_probe_rc pveam)"

pvesm() { printf 'live-storage\n'; }
pvesh() { printf 'live-nextid\n'; }
pveam() { printf 'live-template\n'; }

check "PVE storage probe result is reused" "probe-storage" "$(csng_pve_storage_status)"
check "PVE storage content probe result is reused" "probe-rootdir" "$(csng_pve_storage_status rootdir)"
check "PVE template probe falls back to command" "live-template" "$(csng_pve_template_catalog)"
check "PVE nextid probe falls back to command" "live-nextid" "$(csng_pve_nextid)"

# Deterministic host-fact coverage, independent of the machine running the test.
uname() {
	case "${1:-}" in
		-r) printf 'test-kernel\n' ;;
		-m) printf 'test-arch\n' ;;
		*) return 1 ;;
	esac
}
systemd-detect-virt() {
	case "${1:-}" in
		--vm) printf 'kvm\n' ;;
		--container) printf 'lxc\n' ;;
		*) return 1 ;;
	esac
}
csng_host_probe
check "host kernel fact is captured" "test-kernel" "$_CSNG_HOST_KERNEL"
check "host architecture fact is captured" "test-arch" "$_CSNG_HOST_ARCH"
check "VM virtualization fact is captured" "kvm" "$_CSNG_HOST_VIRT"
check "container virtualization fact is captured" "lxc" "$_CSNG_HOST_CONTAINER"

# PVE platform detection takes precedence over container markers.
pveversion() { :; }
unset _CSNG_PLATFORM
check "PVE platform is detected" "pve" "$(csng_platform_detect)"
unset -f pveversion

# A detected container is classified independently of PVE command availability.
_CSNG_HOST_CONTAINER=lxc
_saved_path="$PATH"
PATH="$_CSNG_PROBE_DIR"
csng_platform_detect >/dev/null
PATH="$_saved_path"
check "container platform is detected" "container" "$_CSNG_PLATFORM"

unset var_os var_version
csng_runtime_os_detect
expected_os="$(. /etc/os-release; printf '%s' "$ID")"
expected_version="$(. /etc/os-release; printf '%s' "$VERSION_ID")"
check "container OS is populated from os-release" "$expected_os" "$var_os"
check "container version is populated from os-release" "$expected_version" "$var_version"

var_os=caller-os
var_version=caller-version
csng_runtime_os_detect
check "caller OS value is preserved" "caller-os" "$var_os"
check "caller OS version is preserved" "caller-version" "$var_version"

printf '%s passed, %s failed\n' "$passed" "$failed"
((failed == 0))
