#!/usr/bin/env bash
_csng_boot="${CSNG_CORE_ROOT:-$(dirname "${BASH_SOURCE[0]}")/../../../}/core/build.func"
source "$_csng_boot" 2> /dev/null || source <(curl -fsSL "${CSNG_CORE_URL:-https://raw.githubusercontent.com/jfgibbins/csng-core/main}/core/build.func")

# UBUNTU-INSTALL.SH — DISTRIBUTION INSTALL ENTRY POINT
# Reserved for the Ubuntu installation workflow.
# Implementation is pending; this file establishes the dev build target.
# This is separate from the CT creation script in ../ct/.
