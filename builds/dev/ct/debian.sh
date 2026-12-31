#!/usr/bin/env bash
_csng_boot="${CSNG_CORE_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../../../core}/build.func"
[[ -f "$_csng_boot" && -r "$_csng_boot" ]] && source "$_csng_boot" ||
	source <(curl -fsSL "${CSNG_CORE_URL:-https://raw.githubusercontent.com/jfgibbins/csng-core/main}/core/build.func")

# Copyright (c) 2021-2026 tteck | community-scripts ORG
# Author: tteck (tteckster)
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://www.debian.org/

APP="Debian"

var_tags="${var_tags:-os}"
var_cpu="${var_cpu:-1}"
var_ram="${var_ram:-512}"
var_disk="${var_disk:-2}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
var_arm64="${var_arm64:-yes}"
var_unprivileged="${var_unprivileged:-1}"

header_info "$APP"
variables
color
catch_errors

function update_script() {
	header_info
	check_container_storage
	check_container_resources
	if [[ ! -d /var ]]; then
		msg_error "No ${APP} Installation Found!"
		exit
	fi
	msg_info "Updating $APP LXC"
	apt_update_safe
	$STD apt -y upgrade
	msg_ok "Updated $APP LXC"
	msg_ok "Updated successfully!"
	exit
}

mode=userdefaults start
build_container
description

msg_ok "Completed successfully!"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
