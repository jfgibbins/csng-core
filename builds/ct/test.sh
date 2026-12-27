#!/usr/bin/env bash

_cs_boot="${COMMUNITY_SCRIPTS_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/core/build.func"
source "$_cs_boot" 2>/dev/null || source <(curl -fsSL "${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}/core/build.func")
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
