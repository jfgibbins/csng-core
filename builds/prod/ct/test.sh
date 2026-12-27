#!/usr/bin/env bash

_csng_test_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" > /dev/null 2>&1 && pwd -P)" || exit 1
_csng_boot="${_csng_test_dir}/../../../core/build.func"

# Load the local engine.
[[ -f "$_csng_boot" ]] || {
	printf 'Unable to locate the local CSNG engine: %s\n' "$_csng_boot" >&2
	exit 1
}
# shellcheck disable=SC1090
source "$_csng_boot" || exit 1

unset _csng_test_dir _csng_boot

# Application definition.
APP="Debian"

var_tags="${var_tags:-os}"
var_cpu="${var_cpu:-1}"
var_ram="${var_ram:-512}"
var_disk="${var_disk:-2}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
var_unprivileged="${var_unprivileged:-1}"

# Run the CT lifecycle.
header_info "$APP"
variables
color
catch_errors
start
build_container
description
msg_ok "Completed successfully!\n"
