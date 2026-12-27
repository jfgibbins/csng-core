#!/usr/bin/env bash
_csng_core_sha="$(curl -fsSL -H 'Cache-Control: no-cache' "https://api.github.com/repos/jfgibbins/csng-core/commits/main?cb=$(date +%s)" | sed -n 's/.*"sha"[[:space:]]*:[[:space:]]*"\([0-9a-f]\{40\}\)".*/\1/p' | head -n 1)" &&
	CSNG_CORE_URL="https://raw.githubusercontent.com/jfgibbins/csng-core/${_csng_core_sha}" bash -c "$(curl -fsSL -H 'Cache-Control: no-cache' "https://raw.githubusercontent.com/jfgibbins/csng-core/${_csng_core_sha}/builds/prod/ct/test.sh")"
