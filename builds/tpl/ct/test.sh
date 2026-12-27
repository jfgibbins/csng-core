#!/usr/bin/env bash
_csng_test_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" > /dev/null 2>&1 && pwd -P)" || exit 1
_csng_boot="${_csng_test_dir}/../../../core/build.func"
if [[ ! -f "$_csng_boot" ]]; then
	printf 'Unable to locate the local CSNG engine: %s\\n' "$_csng_boot" >&2
	exit 1
fi
# shellcheck disable=SC1090
source "$_csng_boot" || {
	printf 'Unable to load the local CSNG engine: %s\\n' "$_csng_boot" >&2
	exit 1
}
unset _csng_test_dir _csng_boot

# Fail before running an application when the engine API is incomplete.
_csng_required_functions=(header_info variables color catch_errors start build_container description msg_ok)
_csng_missing_functions=()
for _csng_function in "${_csng_required_functions[@]}"; do
	declare -F "$_csng_function" > /dev/null || _csng_missing_functions+=("$_csng_function")
done
if (("${#_csng_missing_functions[@]}" > 0)); then
	printf 'CSNG engine API is incomplete; missing functions:\\n' >&2
	printf '  - %s\\n' "${_csng_missing_functions[@]}" >&2
	exit 127
fi
unset _csng_required_functions _csng_missing_functions _csng_function

# This standalone engine test is outside the scripts checkout. Require its
# independently selected local scripts root instead of silently using URLs.
if [[ -z "${CSNG_SCRIPTS_ROOT:-}" ]]; then
	printf 'CSNG_SCRIPTS_ROOT is unset; select the local csng scripts checkout.\\n' >&2
	exit 2
fi
if [[ ! -d "${CSNG_SCRIPTS_ROOT}/scripts" || ! -d "${CSNG_SCRIPTS_ROOT}/stacks" ]]; then
	printf 'CSNG_SCRIPTS_ROOT is not a csng checkout (expected scripts/ and stacks/): %s\\n' "${CSNG_SCRIPTS_ROOT}" >&2
	exit 2
fi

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
msg_ok "Completed successfully!\\n"
