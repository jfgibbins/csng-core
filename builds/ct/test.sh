#!/usr/bin/env bash

_csng_core_root="${CSNG_CORE_DIR:-}"
if [[ -z "$_csng_core_root" && -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
	_csng_core_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." >/dev/null 2>&1 && pwd -P)"
fi
if [[ -n "$_csng_core_root" && -f "${_csng_core_root}/core/build.func" ]]; then
	CSNG_CORE_DIR="$_csng_core_root"
else
	_csng_core_tmp="$(mktemp -d)" || exit 1
	CSNG_CORE_URL="${CSNG_CORE_URL:-https://raw.githubusercontent.com/jfgibbins/csng-core/main}"
	for _csng_file in core/build.func core/runtime.func core/shared/msg.func pve/lxc.func; do
		mkdir -p "${_csng_core_tmp}/$(dirname -- "$_csng_file")"
		curl -fsSL "${CSNG_CORE_URL}/${_csng_file}" -o "${_csng_core_tmp}/${_csng_file}" || {
			rm -rf -- "$_csng_core_tmp"
			printf 'CSNG core: unable to download %s\n' "$_csng_file" >&2
			exit 1
		}
	done
	CSNG_CORE_DIR="$_csng_core_tmp"
	trap 'rm -rf -- "$_csng_core_tmp"' EXIT
fi
export CSNG_CORE_DIR CSNG_CORE_URL
source "${CSNG_CORE_DIR}/core/build.func" || exit $?
unset _csng_core_root _csng_core_tmp _csng_file
# Application definition
APP="Debian"

var_tags="${var_tags:-os}"
var_cpu="${var_cpu:-1}"
var_ram="${var_ram:-512}"
var_disk="${var_disk:-2}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
var_unprivileged="${var_unprivileged:-1}"

# Stage 1: script initialization
header_info "$APP"
variables
color
catch_errors

# Stage 2: create and start the container
start
build_container

# Stages 3–5: initialize, install, and configure inside the container

# Stage 6: finalize
description
msg_ok "Completed successfully!\n"
