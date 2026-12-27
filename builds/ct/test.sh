#!/usr/bin/env bash
_csng_boot="${CSNG_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/build.func"
source "$_csng_boot" 2> /dev/null || source <(curl -fsSL "${CSNG_CORE_URL:-https://raw.githubusercontent.com/jfgibbins/csng-core/main}/core/build.func")

#definitions
APP="Debian" #prefer as a function, takes explicit arg or file name, similiar to how CSNG does now, handles normalizing and assignment to other variables for use elsewhere

var_tags="${var_tags:-os}" # prefer similiar to my ct_* commands where a command takes multiple args to assing a given subject
var_cpu="${var_cpu:-1}"    # another idea along with ct_resources would be fucntiins such as names, similar to waht compute instances are called in cloud that are fucntins that assign the ram, cpu, etc
var_ram="${var_ram:-512}"
var_disk="${var_disk:-2}"
var_os="${var_os:-debian}" # again simliar to ct_os in concept, similiar to above idea where I can have functions named resolute_racoon or something like that, ubuntu_latest, etc
var_version="${var_version:-13}"
var_arm64="${var_arm64:-yes}"             # no use for me really
var_unprivileged="${var_unprivileged:-1}" # prefer to have assignment as well as templates pisslbe, dont use much beyond just unpriv curently, but leave room for more

#stage 1 script init
header_info "$APP" # prefer much mroe than what it does now with clear; and print in block letters at top, thinking multipart windows, with a header and description across top, an excution area bvelow where it shows progress and stages, and a very botom area with a progress indicator, like progress meter, possible right window that show sa trace, debug, amore detailed info that srolls by
variables          # always forget all the crap this does, bu some of it is jus tin the wrong sequesnce
color              # good, expand, adjust to csng
catch_errors       #expanded trapping like I have now with debug t do better job of debug options

#stage 2 build ct/vm
start
build_container

#stage 3-5 init, install, close out inside ct/vm

#stage6 6 close out script
description # implement custom descriptions for proxmox
#new function to collect the end reporitng from the apps and such that got installed and reported out  at end

msg_ok "Completed successfully!\n"
