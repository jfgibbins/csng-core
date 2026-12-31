#!/usr/bin/env bash
set -euo pipefail

CORE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

for launcher in ubuntu.sh debian.sh; do
	launcher_path="$CORE_DIR/builds/dev/ct/$launcher"
	default_dir="$tmp/default-${launcher%.sh}"
	default_stub="$default_dir/builds/dev/ct/$launcher"
	mkdir -p "$default_dir/core" "$(dirname "$default_stub")"
	sed -n '2,4p' "$launcher_path" >"$default_stub"
	cat >>"$default_stub" <<'EOF'
printf 'bootstrap=%s\n' "$BOOTSTRAP_MARKER"
printf 'root=%s\n' "${CSNG_CORE_ROOT:-unset}"
EOF
	cat >"$default_dir/core/build.func" <<'EOF'
CSNG_CORE_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
BOOTSTRAP_MARKER=default
EOF
	output="$(BOOTSTRAP_MARKER='' bash "$default_stub")"
	[[ "$output" == *"bootstrap=default"* && "$output" == *"root=$default_dir/core"* ]]

	stub="$tmp/${launcher%.sh}.sh"
	sed -n '2,4p' "$launcher_path" >"$stub"
	cat >>"$stub" <<'EOF'
printf 'bootstrap=%s\n' "$BOOTSTRAP_MARKER"
printf 'root=%s\n' "${CSNG_CORE_ROOT:-unset}"
EOF
	engine="$tmp/core-${launcher%.sh}"
	mkdir -p "$engine"
	printf 'BOOTSTRAP_MARKER=override\n' >"$engine/build.func"
	output="$(CSNG_CORE_ROOT="$engine" BOOTSTRAP_MARKER='' bash "$stub")"
	[[ "$output" == *"bootstrap=override"* && "$output" == *"root=$engine"* ]]

	cat >"$tmp/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$URL_LOG"
printf 'BOOTSTRAP_MARKER=remote\n'
EOF
	chmod +x "$tmp/curl"
	output="$(
		PATH="$tmp:$PATH" URL_LOG="$tmp/url" \
			CSNG_CORE_ROOT="$tmp/missing-${launcher%.sh}" \
			CSNG_CORE_URL=https://example.invalid/core BOOTSTRAP_MARKER='' \
			bash "$stub" 2>"$tmp/remote.err"
	)"
	[[ "$output" == *"bootstrap=remote"* ]]
	[[ ! -s "$tmp/remote.err" ]]
	grep -Fq 'https://example.invalid/core/core/build.func' "$tmp/url"

	internet_dir="$tmp/internet/tree/a/b"
	mkdir -p "$internet_dir"
	output="$(
		cd "$internet_dir"
		env -u CSNG_CORE_ROOT PATH="$tmp:$PATH" URL_LOG="$tmp/internet-url" \
			CSNG_CORE_URL=https://example.invalid/core BOOTSTRAP_MARKER='' \
			bash -c "$(cat "$stub")" 2>"$tmp/internet.err"
	)"
	[[ "$output" == *"bootstrap=remote"* ]]
	[[ ! -s "$tmp/internet.err" ]]
	grep -Fq 'https://example.invalid/core/core/build.func' "$tmp/internet-url"
done

printf 'PASS local path, CSNG_CORE_ROOT override, and internet-fed remote fallback\n'
