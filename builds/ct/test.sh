#!/usr/bin/env bash

_csng_root="${CSNG_CORE_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." > /dev/null 2>&1 && pwd -P)}"
_csng_boot="${_csng_root}/core/build.func"

#  fucking garbage
# if [[ -f "$_csng_boot" ]]; then
#   source "$_csng_boot" || exit $?
# else
#   _csng_boot_tmp="$(mktemp)" || exit 1
#   if ! curl -fsSL --retry 3 --retry-delay 1 --retry-connrefused --connect-timeout 10 \
#     "${CSNG_CORE_URL:-https://raw.githubusercontent.com/jfgibbins/csng-core/main}/core/build.func" \
#     -o "$_csng_boot_tmp"; then
#     rm -f "$_csng_boot_tmp"
#     printf 'Unable to download the CSNG build engine.\n' >&2
#     exit 1
#   fi
#   source <(cat "$_csng_boot_tmp")
#   _csng_boot_rc=$?
#   rm -f "$_csng_boot_tmp"
#   (( _csng_boot_rc == 0 )) || exit "$_csng_boot_rc"
# fi
# unset _csng_root _csng_boot _csng_boot_tmp _csng_boot_rc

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
