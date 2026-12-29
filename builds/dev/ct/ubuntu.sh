#!/usr/bin/env bash
_csng_boot="${CSNG_CORE_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../../../}/core/build.func"
source "$_csng_boot" || source <(curl -fsSL "${CSNG_CORE_URL:-https://raw.githubusercontent.com/jfgibbins/csng-core/main}/core/build.func")

# Copyright (c) 2021-2026 tteck | community-scripts ORG
# Author: tteck (tteckster)
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://ubuntu.com/

APP="Ubuntu"

var_tags="${var_tags:-os}"
var_cpu="${var_cpu:-1}"
var_ram="${var_ram:-512}"
var_disk="${var_disk:-2}"
var_os="${var_os:-ubuntu}"
var_version="${var_version:-26.04}"
var_arm64="${var_arm64:-yes}"
var_unprivileged="${var_unprivileged:-1}"

header_info "$APP"
variables

# Presentation test: exercise spinner start, wait, and completion messages.
msg_info "Presentation test: preparing Ubuntu environment"
sleep 3
msg_ok "Presentation test: Ubuntu environment ready"

msg_info "Presentation test: checking container configuration"
sleep 4
msg_ok "Presentation test: container configuration checked"

msg_info "Presentation test: finalizing initialization"
sleep 3
msg_ok "Presentation test: initialization checks complete"

# Presentation test: fill the main panel to verify its scrolling behavior.
for ((i = 1; i <= 40; i++)); do
	printf -v test_line '%02d' "$i"
	msg_ok "Presentation test: main panel line ${test_line}"
done
# color
# catch_errors

function update_script() {
	header_info
	check_container_storage
	check_container_resources
	if [[ ! -d /var ]]; then
		msg_error "No ${APP} Installation Found!"
		exit
	fi
	msg_info "Updating ${APP} LXC"
	apt_update_safe
	$STD apt -y upgrade
	msg_ok "Updated ${APP} LXC"
	msg_ok "Updated successfully!"
	exit
}

mode=userdefaults start
build_container
description

msg_ok "Completed successfully!"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"

msg_info "Presentation test: waiting for text input"
msg_input "Input: " input_value
msg_ok "Presentation test: text input received"

msg_info "Presentation test: waiting for password input"
msg_password "Password: " password_value
msg_ok "Presentation test: password input received"

msg_info "Presentation test: waiting for pause"
msg_pause
msg_ok "Presentation test: pause completed"
