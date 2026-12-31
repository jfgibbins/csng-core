#!/usr/bin/env bash
set -euo pipefail

CORE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "$CORE_DIR/core/ui/validate.func"
source "$CORE_DIR/core/ui/defaults.func"

msg_warn() { :; }
msg_error() { printf '%s\n' "$*" >&2; }
msg_info() { :; }
msg_ok() { :; }
msg_custom() { :; }
validate_hostname() { return 0; }
is_ip_range() { return 1; }
resolve_os_version() { :; }
detect_lxc_platform() { printf 'pve\n'; }
lvs() { return 0; }
pvesh() { return 1; }
_vmid_config_exists() { return 1; }

APP=Test
NSAPP=test
NEXTID=456
timezone=UTC
var_os=ubuntu
var_version=24.04
var_template_ctid_start=700
var_clone_ctid_start=850

var_method=normal
unset var_ctid
base_settings
[[ "$CT_ID" == "456" ]]

var_method=template
unset var_ctid
base_settings
[[ "$CT_ID" == "700" ]]

var_method=clone
unset var_ctid
base_settings
[[ "$CT_ID" == "850" ]]

var_method=template
var_ctid=321
base_settings
[[ "$CT_ID" == "321" ]]

var_method=normal
var_ctid=50
base_settings
[[ "$CT_ID" == "100" ]]

printf 'PASS CTID defaults, reserved IDs, and Proxmox minimum\n'
