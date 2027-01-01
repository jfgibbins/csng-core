#!/usr/bin/env bash
set -euo pipefail

_test_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
bash "$_test_root/launcher-bootstrap.sh"
bash "$_test_root/variables.sh"
bash "$_test_root/ctid-settings.sh"
bash "$_test_root/container-lifecycle.sh"
bash "$_test_root/start-preflight.sh"
bash "$_test_root/start-loaded-modules.sh"
bash "$_test_root/initialization.sh"
bash "$_test_root/mode-selection.sh"
bash "$_test_root/build-report.sh"
bash "$_test_root/messages.sh"
bash "$_test_root/ncurses.sh"
bash "$_test_root/probe-lifecycle.sh"
