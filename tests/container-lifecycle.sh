#!/usr/bin/env bash
set -euo pipefail

CORE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'release_ctid_reservation; rm -rf -- "$tmp"' EXIT

source "$CORE_DIR/core/ui/menu.func"
source "$CORE_DIR/core/pve/backend.func"

_CSNG_CTID_LOCK_DIR="$tmp/locks"
_CSNG_PVE_CONFIG_ROOT="$tmp/pve"
mkdir -p "$_CSNG_PVE_CONFIG_ROOT/lxc"

msg_warn() { printf 'WARN:%s\n' "$*" >> "$tmp/messages"; }
msg_error() { printf 'ERROR:%s\n' "$*" >> "$tmp/messages"; }
msg_info() { :; }
msg_ok() { :; }
validate_container_id() {
	local id="$1" occupied
	((10#$id >= 100)) || return 1
	for occupied in "${occupied_ids[@]:-}"; do
		[[ "$id" == "$occupied" ]] && return 1
	done
	return 0
}
runtime_script_status_guard() { return 0; }
_csng_source_repo_file() { :; }
pveversion() { :; }

declare -a occupied_ids=()
NSAPP=testapp
var_method=normal
prepare_container
[[ "$var_method" == normal && "${var_update:-0}" == 0 ]]

unset _CSNG_CONTAINER_PREPARED_METHOD
var_method=template
var_tags=community-script
prepare_container
[[ "$var_tags" == "community-script;template" ]]

unset _CSNG_CONTAINER_PREPARED_METHOD
var_method=clone
unset var_tags var_linked_clone var_linked_clone_source
prepare_container
[[ "$var_tags" == template && "$var_linked_clone" == 0 ]]

cat > "$_CSNG_PVE_CONFIG_ROOT/lxc/850.conf" <<'EOF'
hostname: testapp
tags: community-script;template
template: 0
EOF
unset _CSNG_CONTAINER_PREPARED_METHOD var_ctid
var_method=update
prepare_container
[[ "$var_update" == 1 && "$var_ctid" == 850 && "$CT_ID" == 850 ]]

rm -f "$_CSNG_PVE_CONFIG_ROOT/lxc/850.conf"
unset _CSNG_CONTAINER_PREPARED_METHOD var_ctid var_tags
var_method=update
prepare_container
[[ "$var_method" == template && "$var_update" == 0 && "$var_tags" == template ]]

var_method=normal
unset var_ctid CT_ID CSNG_CTID_LOCK_FD CSNG_CTID_LOCKED_ID
NEXTID=250
occupied_ids=(250)
reserve_ctid
[[ "$var_ctid" == 251 && "$CT_ID" == 251 ]]
first_fd="$CSNG_CTID_LOCK_FD"
reserve_ctid
[[ "$CSNG_CTID_LOCK_FD" == "$first_fd" && "$CSNG_CTID_LOCKED_ID" == 251 ]]
release_ctid_reservation
[[ -z "${CSNG_CTID_LOCK_FD:-}" && -z "${CSNG_CTID_LOCKED_ID:-}" ]]

var_ctid=310
CT_ID=310
var_method=normal
reserve_ctid
compat_fd="$CSNG_CTID_LOCK_FD"
unset CSNG_CTID_LOCKED_ID
reserve_ctid
[[ "$CSNG_CTID_LOCK_FD" == "$compat_fd" && "$CSNG_CTID_LOCKED_ID" == 310 ]]
release_ctid_reservation

exec {external_fd}> "$_CSNG_CTID_LOCK_DIR/csng-ctid-320.lock"
flock -n "$external_fd"
unset var_ctid CT_ID
CT_ID=320
occupied_ids=()
reserve_ctid
[[ "$var_ctid" == 321 && "$CT_ID" == 321 ]]
flock -u "$external_fd"
exec {external_fd}>&-
release_ctid_reservation

unset var_ctid
CT_ID=50
occupied_ids=()
reserve_ctid
[[ "$var_ctid" == 100 && "$CT_ID" == 100 ]]
release_ctid_reservation

var_method=template
unset var_ctid CT_ID
var_template_ctid_start=700
reserve_ctid
[[ "$var_ctid" == 700 ]]
release_ctid_reservation

var_method=clone
unset var_ctid CT_ID
var_clone_ctid_start=850
reserve_ctid
[[ "$var_ctid" == 850 ]]
release_ctid_reservation

var_method=update
var_update=1
var_ctid=850
occupied_ids=(850)
reserve_ctid
[[ "$var_ctid" == 850 && "$CT_ID" == 850 ]]
release_ctid_reservation

var_method=normal
var_update=0
unset var_ctid CT_ID CSNG_CTID_LOCKED_ID
NEXTID=550
install_script() {
	[[ -z "${var_ctid:-}" ]]
	CT_ID=551
}
start userdefaults
[[ "$var_ctid" == 551 && "$CT_ID" == 551 && "$CSNG_CTID_LOCKED_ID" == 551 ]]
exec {probe_fd}> "$_CSNG_CTID_LOCK_DIR/csng-ctid-551.lock"
if flock -n "$probe_fd"; then
	flock -u "$probe_fd"
	exec {probe_fd}>&-
	printf 'FAIL start did not retain the selected CTID lock\n' >&2
	exit 1
fi
exec {probe_fd}>&-
release_ctid_reservation

var_ctid=560
CT_ID=560
occupied_ids=()
reserve_ctid
old_fd="$CSNG_CTID_LOCK_FD"
install_script() { CT_ID=561; }
start userdefaults
[[ "$var_ctid" == 561 && "$CT_ID" == 561 && "$CSNG_CTID_LOCKED_ID" == 561 ]]
[[ "$CSNG_CTID_LOCK_FD" != "$old_fd" ]]
exec {probe_fd}> "$_CSNG_CTID_LOCK_DIR/csng-ctid-560.lock"
flock -n "$probe_fd"
flock -u "$probe_fd"
exec {probe_fd}>&-
release_ctid_reservation

var_ctid=570
CT_ID=570
reserve_ctid
install_script() { return 37; }
if start userdefaults; then
	printf 'FAIL start should propagate install_script failure\n' >&2
	exit 1
else
	start_status=$?
	[[ "$start_status" == 37 ]]
fi
[[ -z "${CSNG_CTID_LOCK_FD:-}" ]]

printf 'PASS container preparation, CTID locking, and start preservation\n'
