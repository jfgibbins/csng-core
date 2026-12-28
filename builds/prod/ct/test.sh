#!/usr/bin/env bash
_csng_boot="${CSNG_CORE_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../../../}/core/build.func"
source "$_csng_boot" 2>/dev/null || source <(curl -fsSL "${CSNG_CORE_URL:-https://raw.githubusercontent.com/jfgibbins/csng-core/main}/core/build.func")

# Do not report a successful CT build when the lifecycle is not available.
_csng_required_functions=(header_info variables color catch_errors start build_container description)
_csng_missing_functions=()
for _csng_function in "${_csng_required_functions[@]}"; do
	declare -F "$_csng_function" >/dev/null || _csng_missing_functions+=("$_csng_function")
done
if (("${#_csng_missing_functions[@]}" > 0)); then
	printf 'ERROR: CT lifecycle is incomplete; missing functions: %s\\n' "${_csng_missing_functions[*]}" >&2
	exit 127
fi
unset _csng_required_functions _csng_missing_functions _csng_function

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
msg_ok "Completed successfully!\\n"
