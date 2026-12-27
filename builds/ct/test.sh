#!/usr/bin/env bash

_csng_boot="${CSNG_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../..}/core/build.func"
source "$_csng_boot" 2>/dev/null || source <(curl -fsSL "${CSNG_CORE_URL:-https://raw.githubusercontent.com/jfgibbins/csng-core/main}/core/build.func")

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
