#!/usr/bin/env bash
set -euo pipefail

CORE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
_CSNG_LOADED_MODULES=()

_csng_source_repo_file() { return 0; }
ncurses_init() { :; }
set_std_mode() { :; }
warnings=()
msg_warn() { warnings+=("$*"); }

unset dev_mode debug_mode DEV_MODE_LOGS
source "$CORE_DIR/core/ui/build-ui.func"

APP="PKI Stack"
var_os="Arch Linux"
var_install="custom-install"
var_cpu=2
var_ram=512
var_disk=2
CT_TYPE=0
declare -A OS_LATEST_VERSION=(
	[ubuntu]="26.04"
	[debian]="13"
	[alpine]="3.24"
)
declare -A OS_CODENAME=(
	[ubuntu:26.04]="resolute"
	[debian:13]="trixie"
)

variables

[[ "$var_os" == "archlinux" ]]
[[ "${warnings[0]}" == *"using 'archlinux'"* ]]
[[ "$NSAPP" == "pkistack" ]]
[[ "$var_install" == "custom-install" ]]
[[ "$var_template_ctid_start" == "800" ]]
[[ "$var_clone_ctid_start" == "900" ]]
[[ "$CTTYPE" == "0" ]]
[[ "$DEBIAN_DEFAULT_CODENAME" == "trixie" ]]
[[ "$UBUNTU_DEFAULT_CODENAME" == "resolute" ]]
[[ "$ALPINE_DEFAULT_VERSION" == "3.24" ]]
[[ "$APP_DEFAULT_CPU" == "2" && "$APP_DEFAULT_RAM" == "512" && "$APP_DEFAULT_DISK" == "2" ]]
[[ "$EXECUTION_ID" == "$RANDOM_UUID" && "${#SESSION_ID}" == 8 ]]
[[ "$KERNEL_VERSION" == "$(uname -r)" ]]

(
	unset var_install
	var_method=normal
	variables
	[[ "$var_install" == "pkistack-install" ]]
)

(
	unset CT_TYPE CTTYPE
	var_method=normal
	variables
	[[ "$CTTYPE" == "1" ]]
)

(
	unset var_install
	var_method=template
	variables
	[[ -z "${var_install:-}" ]]
	var_install="caller-selected-install"
	variables
	[[ "$var_install" == "caller-selected-install" ]]
)

(
	var_template_ctid_start=700
	var_clone_ctid_start=850
	variables
	[[ "$var_template_ctid_start" == "700" ]]
	[[ "$var_clone_ctid_start" == "850" ]]
)

(
	unset OS_LATEST_VERSION OS_CODENAME
	unset DEBIAN_DEFAULT_CODENAME UBUNTU_DEFAULT_CODENAME ALPINE_DEFAULT_VERSION
	variables
	[[ "$DEBIAN_DEFAULT_CODENAME" == "trixie" ]]
	[[ "$UBUNTU_DEFAULT_CODENAME" == "resolute" ]]
	[[ "$ALPINE_DEFAULT_VERSION" == "3.23" ]]
)

printf 'PASS variables preserve upstream defaults and use CSNG OS maps\n'
