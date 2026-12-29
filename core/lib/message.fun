[[ -n "${_CSNG_MESSAGE_LOADED:-}" ]] && return 0
_CSNG_MSG_LOADED=1
# ==============================================================================
# Terminal formatting and display
# ==============================================================================

color() {
	printf -v YW '\033[33m'    # Yellow
	printf -v YWB '\033[93m'   # Bright yellow
	printf -v BL '\033[36m'    # Cyan
	printf -v RD '\033[01;31m' # Bold red
	printf -v BGN '\033[4;92m' # Underlined bright green
	printf -v GN '\033[1;92m'  # Bold bright green
	printf -v DGN '\033[32m'   # Dark green
	printf -v CL '\033[m'      # Reset all formatting

	if [[ -n "${dev_mode:-}" ]]; then
		printf -v BGN '\033[4;91m' # Underlined bright red (dev mode)
		printf -v GN '\033[1;91m'  # Bold bright red (dev mode)
		printf -v DGN '\033[31m'   # Dark red (dev mode)
	fi
}

color_spinner() {
	CS_YW=$'\033[33m'
	CS_YWB=$'\033[93m'
	CS_CL=$'\033[m'
}

formatting() {
	BFR="\\r\\033[K"
	BOLD=$(echo "\033[1m")
	HOLD=" "
	TAB="  "
	TAB3="      "
}

icons() {
	CM="${TAB}✔️${TAB}"
	CROSS="${TAB}✖️${TAB}"
	DNSOK="✔️ "
	DNSFAIL="${TAB}✖️${TAB}"
	INFO="${TAB}💡${TAB}"
	OVERRIDE="${TAB}🔀${TAB}${CL}"
	OS="${TAB}🖥️${TAB}${CL}"
	OSVERSION="${TAB}🌟${TAB}${CL}"
	CONTAINERTYPE="${TAB}📦${TAB}${CL}"
	DISKSIZE="${TAB}💾${TAB}${CL}"
	CPUCORE="${TAB}🧠${TAB}${CL}"
	RAMSIZE="${TAB}🛠️${TAB}${CL}"
	SEARCH="${TAB}🔍${TAB}${CL}"
	VERBOSE_CROPPED="🔍${TAB}"
	VERIFYPW="${TAB}🔐${TAB}${CL}"
	CONTAINERID="${TAB}🆔${TAB}${CL}"
	HOSTNAME="${TAB}🏠${TAB}${CL}"
	BRIDGE="${TAB}🌉${TAB}${CL}"
	NETWORK="${TAB}📡${TAB}${CL}"
	GATEWAY="${TAB}🌐${TAB}${CL}"
	ICON_DISABLEIPV6="${TAB}🚫${TAB}${CL}"
	DEFAULT="${TAB}⚙️${TAB}${CL}"
	MACADDRESS="${TAB}🔗${TAB}${CL}"
	VLANTAG="${TAB}🏷️${TAB}${CL}"
	ROOTSSH="${TAB}🔑${TAB}${CL}"
	CREATING="${TAB}🚀${TAB}${CL}"
	ADVANCED="${TAB}🧩${TAB}${CL}"
	FUSE="${TAB}🗂️${TAB}${CL}"
	GPU="${TAB}🎮${TAB}${CL}"
	HOURGLASS="${TAB}⏳${TAB}"
}

color
formatting
icons

# ==============================================================================
# Shared message state
# ==============================================================================

declare -ga _MSG_BLOCKS=()

declare -ga _MSG_SPINNER_PIDS=()

# ==============================================================================
# Logging
# ==============================================================================

get_active_logfile() {
	if [[ -n "${_HOST_LOGFILE:-}" ]]; then
		echo "$_HOST_LOGFILE"
	elif [[ -n "${INSTALL_LOG:-}" ]]; then
		echo "$INSTALL_LOG"
	elif [[ -n "${BUILD_LOG:-}" ]]; then
		echo "$BUILD_LOG"
	else
		echo "${_CS_RUN_LOG:-/tmp/build-$(date +%Y%m%d_%H%M%S).log}"
	fi
}

_CS_RUN_LOG="${_CS_RUN_LOG:-/tmp/build-$(date +%Y%m%d_%H%M%S).log}"

strip_ansi() {
	if [[ $# -gt 0 ]]; then
		echo -e "$*" | sed 's/\x1b\[[0-9;]*m//g; s/\x1b\[[0-9;]*[a-zA-Z]//g'
	else
		sed 's/\x1b\[[0-9;]*m//g; s/\x1b\[[0-9;]*[a-zA-Z]//g'
	fi
}

log_msg() {
	local msg="$*"
	local logfile
	logfile="$(get_active_logfile)"

	[[ -z "$msg" ]] && return 0
	[[ -z "$logfile" ]] && return 0

	mkdir -p "$(dirname "$logfile")" 2> /dev/null || true

	local clean_msg
	clean_msg=$(strip_ansi "$msg")
	echo "[$(date '+%Y-%m-%d %H:%M:%S')] $clean_msg" >> "$logfile" 2> /dev/null || true
}

# ==============================================================================
# Execution environment helpers
# ==============================================================================

is_verbose_mode() {
	local verbose="${VERBOSE:-${var_verbose:-no}}"
	[[ "$verbose" != "no" ]] && return 0
	[[ ! -t 2 && "${CS_ANIMATION_OK:-0}" != "1" ]]
}

is_alpine() {
	local os_id="${var_os:-${PCT_OSTYPE:-}}"

	if [[ -z "$os_id" && -f /etc/os-release ]]; then
		os_id="$(
			. /etc/os-release 2> /dev/null
			echo "${ID:-}"
		)"
	fi

	[[ "$os_id" == "alpine" ]]
}

_cs_reattach_output() {
	[[ "${_CS_HANGUP:-}" == "1" ]] || return 0

	local log="${_CS_HANGUP_LOG:-}"
	[[ -n "$log" ]] || log="$(get_active_logfile)"
	[[ -n "$log" ]] || return 0

	if [[ -p /dev/stdin || -f /dev/stdin ]]; then
		exec >> "$log" 2>&1
	else
		exec < /dev/null >> "$log" 2>&1
	fi
}

_cs_drop_silent_record() {
	[[ -n "${_SILENT_FAILED_LOG:-}" ]] && rm -f "${_SILENT_FAILED_LOG}.errinfo" 2> /dev/null
	unset _SILENT_FAILED_RC _SILENT_FAILED_CMD _SILENT_FAILED_LINE _SILENT_FAILED_LOG
}

# ==============================================================================
# Spinner primitives
# ==============================================================================

_msg_fit() {
	local msg="$1" reserved="${2:-4}" size cols max

	size="$(stty size 2> /dev/null < /dev/tty)" || size=""
	cols="${size##* }"
	[[ "$cols" =~ ^[1-9][0-9]*$ ]] || cols="${COLUMNS:-}"

	if [[ ! "$cols" =~ ^[1-9][0-9]*$ ]]; then
		printf '%s' "$msg"
		return 0
	fi

	max=$((cols - reserved))
	((max < 10)) && max=10

	if ((${#msg} > max)); then
		printf '%s…' "${msg:0:max-1}"
	else
		printf '%s' "$msg"
	fi
}

spinner() {
	hash -r 2> /dev/null || true

	local chars=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)
	local msg
	msg="$(_msg_fit "${SPINNER_MSG:-Processing...}" 4)"

	local i=0
	while true; do
		local index=$((i++ % ${#chars[@]}))
		printf "\r\033[2K%s %b" "${CS_YWB}${chars[$index]}${CS_CL}" "${CS_YWB}${msg}${CS_CL}"
		sleep 0.1 2> /dev/null || command sleep 0.1 2> /dev/null || break
	done
}

clear_line() {
	tput cr 2> /dev/null || echo -en "\r"
	tput el 2> /dev/null || echo -en "\033[K"
}

_msg_spinner_start() {
	local pid
	spinner &
	pid=$!
	_MSG_SPINNER_PIDS+=("$pid")
	SPINNER_PID="$pid"
}

# Stop every spinner started by this message module, including its sleep child.
stop_spinner() {
	local pid child
	for pid in "${_MSG_SPINNER_PIDS[@]:-}"; do
		[[ "$pid" =~ ^[0-9]+$ ]] || continue
		while IFS= read -r child; do
			[[ "$child" =~ ^[0-9]+$ ]] && kill "$child" 2> /dev/null || true
		done < <(pgrep -P "$pid" 2> /dev/null || true)
		kill "$pid" 2> /dev/null || true
		wait "$pid" 2> /dev/null || true
	done
	_MSG_SPINNER_PIDS=()
	unset SPINNER_PID SPINNER_MSG
	stty sane 2> /dev/null || true
}

# ==============================================================================
# Standard message output
# ==============================================================================

# Print one complete message line through a single formatting path.
_msg_print() {
	local prefix="${1:-}" message="${2:-}" color_code="${3:-}" suffix="${4:-}"
	prefix="${_CSNG_TIMING_PREFIX:-}$prefix"
	unset _CSNG_TIMING_PREFIX
	printf '%b%s%b%s%b\n' "${BFR:-}" "$prefix" "$color_code" "$message" "${CL:-}${suffix}"
}

# ==============================================================================
# Nested message-block handling
# ==============================================================================

_msg_block_resume() {
	((${#_MSG_BLOCKS[@]})) || return 0

	SPINNER_MSG="${_MSG_BLOCKS[-1]}"

	if is_verbose_mode || is_alpine; then
		printf '\r\033[K%b%b%b\n' "${TAB}⏳${TAB}" "${YW}" "${SPINNER_MSG}${CL}" >&2
		return 0
	fi

	color_spinner
	_msg_spinner_start
}

# ==============================================================================
# Public message functions
# ==============================================================================

msg_info() {
	_cs_reattach_output

	local msg="$1"
	[[ -z "$msg" ]] && return

	CS_STEP="$(strip_ansi "$msg")"
	CS_ERROR_MSG=""
	_cs_drop_silent_record

	if ! declare -p MSG_INFO_SHOWN &> /dev/null || ! declare -A MSG_INFO_SHOWN &> /dev/null; then
		declare -gA MSG_INFO_SHOWN=()
	fi

	local sanitized_key
	sanitized_key=$(printf '%s' "$msg" | sed 's/\x1b\[[0-9;]*m//g; s/[^a-zA-Z0-9_]/_/g')

	if [[ -n "${MSG_INFO_SHOWN["$sanitized_key"]+x}" ]]; then
		_MSG_BLOCKS+=("$msg")
		return
	fi

	MSG_INFO_SHOWN["$sanitized_key"]=1

	log_msg "[INFO] $msg"

	stop_spinner
	SPINNER_MSG="$msg"
	_MSG_BLOCKS+=("$msg")

	if is_verbose_mode || is_alpine || [[ -n "${_CSNG_TIMING_PREFIX:-}" ]]; then
		local HOURGLASS="${TAB}⏳${TAB}" timing_prefix="${_CSNG_TIMING_PREFIX:-}"
		unset _CSNG_TIMING_PREFIX
		printf '\r\033[K%b%b%b%b\n' "$timing_prefix" "$HOURGLASS" "${YW}" "${msg}${CL}" >&2

		if [[ "${DEV_MODE_PAUSE:-false}" == "true" ]]; then
			printf '\n%b[PAUSE]%b Press Enter to continue...' "${YWB}" "${CL}" >&2
			read -r < /dev/tty
		fi

		return
	fi

	color_spinner
	_msg_spinner_start

	if [[ "${DEV_MODE_PAUSE:-false}" == "true" ]]; then
		stop_spinner
		printf '\n%b[PAUSE]%b Press Enter to continue...' "${YWB}" "${CL}" >&2
		read -r < /dev/tty
	fi
}

msg_ok() {
	_cs_reattach_output

	local msg="$1"
	[[ -z "$msg" ]] && return

	CS_STEP_DONE="$(strip_ansi "$msg")"
	CS_STEP=""
	CS_ERROR_MSG=""

	_cs_drop_silent_record
	stop_spinner

	((${#_MSG_BLOCKS[@]})) && unset '_MSG_BLOCKS[-1]'

	clear_line
	_msg_print "$CM" "$msg" "$GN"
	log_msg "[OK] $msg"

	local sanitized_key
	sanitized_key=$(printf '%s' "$msg" | sed 's/\x1b\[[0-9;]*m//g; s/[^a-zA-Z0-9_]/_/g')
	unset 'MSG_INFO_SHOWN['"$sanitized_key"']' 2> /dev/null || true

	_msg_block_resume
}

# Emit a severity-classified message outside the informational step lifecycle.
_msg_severity() {
	local level="$1" symbol="$2" color_code="$3" msg="$4"
	_cs_reattach_output
	stop_spinner
	_MSG_BLOCKS=()
	[[ -z "$msg" ]] && return 0
	_msg_print "$symbol" "$msg" "$color_code" >&2
	log_msg "[$level] $msg"
}

# Emergency is the highest syslog severity and terminates the current script.
# The optional second argument is the process exit status.
msg_emerg() {
	local msg="${1:-Fatal error}" rc="${2:-1}"
	if [[ "$rc" =~ ^[0-9]+$ ]]; then
		rc=$((10#$rc))
		((rc >= 1 && rc <= 255)) || rc=1
	else
		rc=1
	fi
	stop_spinner
	msg_error "$msg" EMERG
	exit "$rc"
}
msg_alert() { _msg_severity ALERT "${CROSS:-‼️ }" "$RD" "$*"; }
msg_crit() { _msg_severity CRITICAL "${CROSS:-✖️ }" "$RD" "$*"; }
msg_error() {
	local msg="$1" level="${2:-ERROR}"
	[[ -z "${CS_ERROR_MSG:-}" && -z "${_EH_REPORTING:-}" ]] && CS_ERROR_MSG="$(strip_ansi "$msg")"
	_msg_severity "$level" "${CROSS:-✖️ }" "$RD" "$msg"
}
msg_warn() { _msg_severity WARN "${INFO:-ℹ️ }" "$YWB" "$1"; }
msg_notice() { _msg_severity NOTICE "${INFO:-ℹ️ }" "$BL" "$*"; }
# Emit diagnostics only when their section is selected by debug_mode.
# Usage: msg_debug SECTION "message"
msg_debug() {
	local section="${1,,}" msg
	[[ -n "$section" ]] || return 2
	shift
	csng_debug_enabled "$section" || return 0
	msg="$*"
	[[ -n "$msg" ]] || return 0
	_cs_reattach_output
	stop_spinner
	_msg_print "${SEARCH:-🔧}" "[DEBUG][$section] $msg" "${YWB}"
	log_msg "[DEBUG][$section] $msg"
	_msg_block_resume
}

msg_custom() {
	_cs_reattach_output

	local symbol="${1:-[*]}"
	local color="${2:-\e[36m}"
	local msg="${3:-}"

	[[ -z "$msg" ]] && return

	stop_spinner
	_msg_print "${TAB:-  }${symbol}${TAB:-  }" "$msg" "$color"
	log_msg "$msg"

	_msg_block_resume
}

msg_url() {
	local icon="$1" service="$2" url="$3"

	if (($# != 3)); then
		printf 'ERROR: Usage: msg_url ICON SERVICE URL\n' >&2
		return 1
	fi

	log_msg "$service: $url"

	if [[ -t 1 ]]; then
		printf '%b%s%s: %b\e]8;;%s\e\\%s\e]8;;\e\\%b\n' \
			"${BFR:-}" "${TAB:-  }${icon}${TAB:-  }" "$service" \
			"${BGN:-}" "$url" "$url" "${CL:-}"
	else
		printf '%s%s%s%s: %s\n' "${TAB:-  }" "$icon" "${TAB:-  }" "$service" "$url"
	fi
}

msg_separator() {
	local message="${1:-}"
	local width line pad

	width=$(tput cols 2> /dev/null)
	((width > 0)) || width=80

	if [[ -n "$message" ]]; then
		pad=$((width - ${#message} - 5))
		((pad < 0)) && pad=0
		printf -v line '%*s' "$pad" ''
		printf "%b── %b%s%b ─%s%b\n" "${BFR:-}" "${GN:-}" "$message" "${CL:-}" "${line// /─}" "${CL:-}"
	else
		printf -v line '%*s' "$width" ''
		printf '%b%s\n' "${BFR:-}" "${line// /─}"
	fi
}
