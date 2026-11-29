#!/usr/bin/env bash
set -euo pipefail

temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' EXIT
mkdir -p "$temp/bin with spaces" "$temp/native" "$temp/shim-link"
cp "$(dirname "$0")/../files/codex-router" "$temp/bin with spaces/codex"
ln -s "$temp/bin with spaces/codex" "$temp/shim-link/codex"
cat >"$temp/native/codex" <<'EOF'
#!/usr/bin/env bash
if [[ $# -gt 0 ]]; then
	printf '<%s>\n' "$@"
fi
if [[ -p /dev/fd/0 ]]; then
	cat
fi
EOF
chmod +x "$temp/bin with spaces/codex" "$temp/native/codex"
export PATH="$temp/bin with spaces:$temp/shim-link:$temp/native:$PATH"
export CODEX_AUTO_ROUTE=1 CODEX_AUTO_ROUTE_TRACE=0

sol_low=$'<-m>\n<gpt-6.2-sol>\n<-c>\n<model_reasoning_effort="low">'
sol_medium=$'<-m>\n<gpt-6.2-sol>\n<-c>\n<model_reasoning_effort="medium">'
astra_medium=$'<-m>\n<gpt-6.2-astra>\n<-c>\n<model_reasoning_effort="medium">'

expect() {
	local expected=$1 actual
	shift
	actual=$(codex "$@" </dev/null)
	if [[ $expected != "$actual" ]]; then
		printf 'Args: %s\nExpected:\n%s\nActual:\n%s\n' "$*" "$expected" "$actual" >&2
		return 1
	fi
}

expect "$sol_medium"
expect "$sol_low"$'\n<Fix a typo in README.md>' 'Fix a typo in README.md'
expect "$sol_low"$'\n<Please list the modified files>' 'Please list the modified files'
expect "$sol_low"$'\n<Format src/app.go>' 'Format src/app.go'
expect "$sol_low"$'\n<Rename local variable count to total in app.go>' 'Rename local variable count to total in app.go'
expect "$sol_medium"$'\n<Format everything>' 'Format everything'
expect "$sol_medium"$'\n<Explain what a deadlock is>' 'Explain what a deadlock is'
expect "$sol_medium"$'\n<Diagnose this startup error>' 'Diagnose this startup error'
expect "$sol_medium"$'\n<Fix a typo and update tests>' 'Fix a typo and update tests'
expect "$astra_medium"$'\n<Trace a failure across services>' 'Trace a failure across services'
expect "$astra_medium"$'\n<Fix the race condition in the job queue>' 'Fix the race condition in the job queue'
expect "$astra_medium"$'\n<Diagnose the intermittent failure and add regression tests>' 'Diagnose the intermittent failure and add regression tests'
expect "$astra_medium"$'\n<Design compatibility for all clients>' 'Design compatibility for all clients'
expect "$sol_medium"$'\n<--sandbox>\n<workspace-write>\n<--add-dir>\n<repo with spaces>\n<-->\n<Implement a feature>' \
	--sandbox workspace-write --add-dir 'repo with spaces' -- 'Implement a feature'
expect $'<exec>\n'"$sol_low"$'\n<--json>\n<Show the current branch>' exec --json 'Show the current branch'
expect $'<e>\n'"$sol_low"$'\n<-->\n<Show the current branch>' e -- 'Show the current branch'
expect $'<resume>\n<--last>' resume --last
expect $'<exec>\n<resume>\n<--last>\n<Follow up>' exec resume --last 'Follow up'
expect $'<exec>\n<review>\n<--uncommitted>' exec review --uncommitted
expect $'<mcp>\n<list>' mcp list
expect '<--version>' --version
expect $'<--model=gpt-6.2-astra>\n<Fix a typo>' --model=gpt-6.2-astra 'Fix a typo'
expect $'<exec>\n<-p>\n<work>\n<Fix a typo>' exec -p work 'Fix a typo'
expect $'<-c>\n<model_reasoning_effort="high">\n<Fix a typo>' -c 'model_reasoning_effort="high"' 'Fix a typo'
expect $'<--oss>\n<Fix a typo>' --oss 'Fix a typo'
expect $'<--remote=ws://localhost:9000>\n<Fix a typo>' --remote=ws://localhost:9000 'Fix a typo'
expect $'<--future-flag>\n<Fix a typo>' --future-flag 'Fix a typo'
CODEX_AUTO_ROUTE=0 expect '<Fix a typo>' 'Fix a typo'
[[ $(printf '%s\n' 'extra prompt text' | codex exec 'Fix a typo') == $'<exec>\n<Fix a typo>\nextra prompt text' ]]
[[ $(printf '%s\n' 'stdin prompt' | codex exec -) == $'<exec>\n<->\nstdin prompt' ]]
trace=$(CODEX_AUTO_ROUTE_TRACE=1 codex 'Diagnose this bug and add a test' 2>&1 >/dev/null)
[[ $trace == 'codex router: gpt-6.2-astra (medium reasoning), complexity score 3 [diagnosis, design, or compatibility] [multiple requests]' ]]
printf '%s\n' 'Codex router tests passed'
