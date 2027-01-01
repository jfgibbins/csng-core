#!/usr/bin/env bash
set -euo pipefail

CORE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

msg_error() { printf 'ERROR:%s\n' "$*" >>"$tmp/messages"; }
msg_warn() { printf 'WARN:%s\n' "$*" >>"$tmp/messages"; }
msg_info() { :; }
msg_ok() { :; }
get_active_logfile() { printf '%s\n' "$tmp/apt.log"; }
source "$CORE_DIR/core/core.func"
source "$CORE_DIR/core/pve/backend.func"

declare -a _CSNG_LOADED_MODULES=()
_csng_source_repo_file() { :; }
ncurses_init() { :; }
set_std_mode() { :; }
source "$CORE_DIR/core/ui/build-ui.func"
ENABLE_PREFLIGHT=1
if run_preflight; then
	printf 'FAIL enabled preflight silently succeeded without an implementation\n' >&2
	exit 1
fi
run_preflight_full() { return 37; }
if run_preflight; then
	printf 'FAIL full preflight status was not propagated\n' >&2
	exit 1
else
	[[ "$?" == 37 ]]
fi
unset -f run_preflight_full

on_pve_host() { return 0; }
pmxcfs_check() { :; }
PVEVERSION=9.3.1
pve_check
PVEVERSION=8.9.12
pve_check
if (PVEVERSION=9.4.0; pve_check); then
	printf 'FAIL unsupported PVE minor version was accepted\n' >&2
	exit 1
fi

for helper in \
	shell_check root_check pve_check ensure_whiptail arch_check arm64_notice ssh_check \
	storage_content_check _pveam_available _pveam_update apt_update_safe \
	select_storage validate_storage_space _lxc_catalog_fetch _lxc_catalog_path; do
	declare -F "$helper" >/dev/null || {
		printf 'FAIL missing startup helper: %s\n' "$helper" >&2
		exit 1
	}
done

_csng_probe_read() {
	[[ "$1" == pveam ]] || return 1
	printf 'cached-template\n'
}
[[ "$(_pveam_available)" == cached-template ]]

dropped_probe=""
_csng_probe_drop() { dropped_probe="$*"; }
bounded_command() { bounded_args="$*"; }
_cs_bounded() { bounded_command "$@"; }
_pveam_update
[[ "$dropped_probe" == pveam && "$bounded_args" == "30 pveam update" ]]

apt-get() { return 0; }
apt_update_safe

csng_pve_storage_status() {
	local content="${1:-}"
	printf 'Name Type Status Total Used Available\n'
	case "$content" in
		rootdir)
			printf 'local-lvm lvmthin active 10000000 1000 9999000\n'
			;;
		vztmpl)
			printf 'local dir active 10000000 1000 9999000\n'
			;;
		*)
			printf 'local-lvm lvmthin active 10000000 1000 9999000\n'
			printf 'offline dir disabled 1000000 900000 100000\n'
			;;
	esac
}

select_storage container
[[ "$STORAGE_RESULT" == local-lvm && "$STORAGE_INFO" == *"Free:"* ]]
validate_storage_space local-lvm 4 no
if validate_storage_space offline 1 no; then
	printf 'FAIL disabled storage passed validation\n' >&2
	exit 1
fi

storage_content_check
printf 'PASS startup helper dependencies, PVE catalogs, storage selection, and validation\n'
