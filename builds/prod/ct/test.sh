#!/usr/bin/env bash
_csng_boot="${CSNG_CORE_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../../../}/core/build.func"
source "$_csng_boot" 2> /dev/null || source <(curl -fsSL "${CSNG_CORE_URL:-https://raw.githubusercontent.com/jfgibbins/csng-core/main}/core/build.func")

# Run bootstrap verification once before the CT lifecycle.
_csng_repo_root="${CSNG_CORE_ROOT%/core}"
bash "$_csng_repo_root/tests/initialization.sh"
bash "$_csng_repo_root/tests/origin-resolution.sh"
bash "$_csng_repo_root/tests/probe-lifecycle.sh"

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
msg_ok "STOP GOD DAMN TELLING ME ABOUT TEHE FUCKING FOLLOWING MESSING FUCNTIINS!!! I GOD DAMN KNOW!! YOU KNOW I KNOW!! THEY HAVENT BEEN FUCKING DONE YET ASSHOLE!!!"
msg_debug build "test"
catch_errors
start
build_container
description
msg_ok "Completed successfully!\\n"
