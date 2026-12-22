#!/usr/bin/env bash
# Runs every automated check side by side and prints one line per suite.
# Usage: tools/run_tests.sh [suite ...]     GODOT=/path/to/godot-4.8
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
LOGS=${LOGS:-$(mktemp -d)}
mkdir -p "$LOGS"
declare -A SUITES=(
	[combat]="run_sim_tests.gd"
	[touch]="run_touch_tests.gd"
	[match]="run_match_flow.gd"
	[signatures]="run_rules_tests.gd -- signatures"
	[clashes]="run_rules_tests.gd -- clashes"
	[courts]="run_rules_tests.gd -- courts"
	[routes]="run_rules_tests.gd -- routes"
	[limit-1]="run_rules_tests.gd -- limit ikaro nerin oriel castor mirelle"
	[limit-2]="run_rules_tests.gd -- limit bram hesta aldous corin juno"
	[ai-fair]="run_ai_tests.gd -- fair"
	[ai-levels]="run_ai_tests.gd -- levels"
	[ai-plans]="run_ai_tests.gd -- plans"
	[forms]="run_view_tests.gd -- forms"
	[changes]="run_view_tests.gd -- changes"
	[stress]="run_view_tests.gd -- stress"
	[load-1]="run_view_tests.gd -- load rink saltpan"
	[load-2]="run_view_tests.gd -- load tilewright underbough"
	[load-3]="run_view_tests.gd -- load bellcrest cinder"
	[load-4]="run_view_tests.gd -- load foundry reedmouth"
	[app-menus]="run_app_flow.gd -- '' menus"
	[app-fight]="run_app_flow.gd -- '' fight"
	[app-after]="run_app_flow.gd -- '' after"
)
names=("$@"); [ ${#names[@]} -eq 0 ] && names=("${!SUITES[@]}")
for name in "${names[@]}"; do
	[ -n "${SUITES[$name]:-}" ] || { echo "No suite called $name. Known: ${!SUITES[*]}"; exit 2; }
done
pids=()
for name in "${names[@]}"; do
	eval "args=(${SUITES[$name]})"
	(
		start=$SECONDS
		timeout "${LIMIT:-240}" "$GODOT" --headless --fixed-fps 60 --path game -s "res://tests/${args[0]}" "${args[@]:1}" >"$LOGS/$name.txt" 2>&1
		code=$?
		# A script error leaves the exit code at 0, so look for it as well.
		grep -qE 'SCRIPT ERROR|Parse Error|SHADER ERROR' "$LOGS/$name.txt" && code=1
		summary=$(grep -vE '^\s*$|^Godot Engine|ObjectDB|resources still|^\s+at:' "$LOGS/$name.txt" | tail -n 1)
		if [ $code -eq 0 ]; then echo "PASS $name ($((SECONDS - start))s): $summary"
		else echo "FAIL $name (exit $code, $((SECONDS - start))s)"; grep -E 'FAIL|ERROR|at:' "$LOGS/$name.txt" | head -n 12; fi
		exit $code
	) &
	pids+=($!)
	# Leave one core free.
	while [ "$(jobs -rp | wc -l)" -ge "${JOBS:-$(($(nproc) > 1 ? $(nproc) - 1 : 1))}" ]; do sleep 0.2; done
done
bad=0
for pid in "${pids[@]}"; do wait "$pid" || bad=$((bad + 1)); done
echo "$((${#names[@]} - bad)) of ${#names[@]} suites passed. Logs: $LOGS"
[ "$bad" -eq 0 ]
