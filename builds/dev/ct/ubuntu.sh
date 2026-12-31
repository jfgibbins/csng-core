#!/usr/bin/env bash
_csng_boot="${CSNG_CORE_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../../../core}/build.func"
[[ -f "$_csng_boot" && -r "$_csng_boot" ]] && source "$_csng_boot" ||
	source <(curl -fsSL "${CSNG_CORE_URL:-https://raw.githubusercontent.com/jfgibbins/csng-core/main}/core/build.func")

# Copyright (c) 2021-2026 tteck | community-scripts ORG
# Author: tteck (tteckster)
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://ubuntu.com/

(
	dev_mode=
	debug_mode=
	parse_debug_mode

	msg_separator "Non-interactive message samples"
	msg_custom "◆" "$GN" "Custom message sample"
	msg_url "🌐" "Service URL" "https://example.com"
	msg_ok "Success message sample"
	msg_dev "Developer-only message sample"

	msg_separator "Syslog severity samples (highest to lowest)"
	(msg_emerg "Emergency message sample") || true
	msg_alert "Alert message sample"
	msg_crit "Critical message sample"
	msg_error "Error message sample"
	msg_warn "Warning message sample"
	msg_notice "Notice message sample"
	msg_info "Informational message sample"
	msg_debug build "Debug message sample"
	msg_ok "Severity samples complete"
	msg_separator
)

APP="Ubuntu"

var_tags="${var_tags:-os}"
var_cpu="${var_cpu:-1}"
var_ram="${var_ram:-512}"
var_disk="${var_disk:-2}"
var_os="${var_os:-ubuntu}"
var_version="${var_version:-26.04}"
var_arm64="${var_arm64:-yes}"
var_unprivileged="${var_unprivileged:-1}"

APP="PKI Stack"
APP_DESC=$(
	cat <<- EOF
		PKI Stack
		  Certificate Authority Management
		  ucm01.greywolfe.gw
	EOF
)

# header_info "$APP"
# variables

header_info "Community  Scripts" "$APP_DESC"

# # Presentation test: exercise spinner start, wait, and completion messages.
msg_info "Presentation test: preparing Ubuntu environment"
sleep 2
msg_ok "Presentation test: Ubuntu environment ready"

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

# mode=userdefaults start
# build_container
# description # intentional command not found for diag window

msg_ok "Completed successfully!"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"

# Presentation test: fill the main panel to verify its scrolling behavior.
for ((i = 1; i <= 5; i++)); do
	printf -v test_line '%02d' "$i"
	msg_ok "Presentation test: main panel line ${test_line}"
done
