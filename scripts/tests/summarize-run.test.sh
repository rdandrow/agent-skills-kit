#!/usr/bin/env bash
# shellcheck disable=SC2016  # patterns and commands here hold literal $ and backticks
# Cases for .claude/skills/harvest/summarize-run.sh, on a small hand-made recording
# (the shape `claude -p --output-format stream-json --verbose` writes).
# shellcheck source=scripts/tests/lib.sh
. "$(dirname "$0")/lib.sh"
sum=$KIT/.claude/skills/harvest/summarize-run.sh
export HOME=/srv/tester

init='{"type":"system","subtype":"init","cwd":"/work/repo","claude_code_version":"9.9.9","plugins":[{"name":"kit-dev","path":"/work/kit/plugins/kit-dev","source":"kit-dev@inline","version":"1.2.3"},{"name":"built-in","path":"builtin","source":"built-in@builtin"}]}'
use() { # <id> <tool> <input json> [<parent id>]
	printf '{"type":"assistant","parent_tool_use_id":%s,"message":{"content":[{"type":"tool_use","id":"%s","name":"%s","input":%s}]}}\n' \
		"${4:-null}" "$1" "$2" "$3"
}
res() { printf '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"%s","is_error":%s,"content":"x"}]}}\n' "$1" "$2"; }
result='{"type":"result","subtype":"success","is_error":false,"num_turns":4,"total_cost_usd":0.1234,"permission_denials":[{"tool_name":"Bash","tool_use_id":"c3"}]}'

{
	echo "$init"
	use c1 Skill '{"skill":"kit-dev:run-locally","args":"check only"}'; res c1 false
	use c2 Read '{"file_path":"/work/repo/.claude/project-profile.md"}'; res c2 false
	use c3 Bash '{"command":"touch marker"}'
	echo '{"type":"system","subtype":"permission_denied","tool_use_id":"c3"}'
	res c3 true
	use c4 Bash '{"command":"lsof -nP -iTCP:4173\nsecond line"}'; res c4 true
	use c5 Grep '{"pattern":"TODO","path":"/srv/tester/notes"}' '"c9"'; res c5 false
	use c6 Agent '{"subagent_type":"Explore","description":"find the config"}'
	echo '{"type":"rate_limit_event"}'
	echo "$result"
} >"$T/run.jsonl"

t  "a finished run exits 0"                       0 '^run: success, 4 turns, \$0\.12, claude 9\.9\.9$' "$sum" "$T/run.jsonl"
t  "loaded plugins are listed, built-ins left out" 0 '^plugins: kit-dev 1\.2\.3 \(kit-dev@inline\)$'  "$sum" "$T/run.jsonl"
t  "calls and denials are counted"                0 '^tool calls: 6 \(1 denied\)$'                    "$sum" "$T/run.jsonl"
t  "a skill call shows the skill and its args"    0 ' 1  ok +Skill  kit-dev:run-locally  \(args: check only\)' "$sum" "$T/run.jsonl"
t  "the working directory is shortened"           0 ' 2  ok +Read  <cwd>/\.claude/project-profile\.md' "$sum" "$T/run.jsonl"
t  "a denied call is marked, not called an error" 0 ' 3  DENIED +Bash  touch marker'                  "$sum" "$T/run.jsonl"
t  "a failed call is an error; newlines flatten"  0 ' 4  error +Bash  lsof -nP -iTCP:4173 second line' "$sum" "$T/run.jsonl"
t  "a sub-agent's call is marked; ~ for home"     0 ' 5  ok +Grep \(sub-agent\)  TODO  in ~/notes'    "$sum" "$T/run.jsonl"
t  "a call with no result says so"                0 ' 6  no result +Agent  Explore: find the config'  "$sum" "$T/run.jsonl"

# Long inputs.
long=$(printf 'x%.0s' $(seq 300))
{ echo "$init"; use c1 Bash "{\"command\":\"echo $long\"}"; res c1 false; echo '{"type":"result","subtype":"success","is_error":false,"num_turns":1,"total_cost_usd":0}'; } >"$T/long.jsonl"
tn "no denials: the count line doesn't mention them" 0 'denied'        "$sum" "$T/long.jsonl"
t  "a long command is shortened"                  0 'echo x{195}…$'  "$sum" "$T/long.jsonl"
t  "--full keeps it whole"                        0 'echo x{150}x{150}$'   "$sum" --full "$T/long.jsonl"

# Runs that didn't end well: still summarized, exit 1.
grep -v '"type":"result"' "$T/run.jsonl" >"$T/cut.jsonl"
t  "no result event: cut short, exit 1"           1 '^run: CUT SHORT'         "$sum" "$T/cut.jsonl"
t  "…and its calls are still listed"              1 ' 1  ok +Skill'           "$sum" "$T/cut.jsonl"
{ head -n 3 "$T/run.jsonl"; printf '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"c7","na'; } >"$T/torn.jsonl"
t  "a last line cut off mid-JSON: cut short"      1 '^run: CUT SHORT'         "$sum" "$T/torn.jsonl"
t  "…with the calls before it"                    1 '^tool calls: 1$'         "$sum" "$T/torn.jsonl"
{ echo "$init"; echo '{"type":"result","subtype":"error_max_turns","is_error":true,"num_turns":9,"total_cost_usd":1}'; } >"$T/err.jsonl"
t  "an errored result exits 1"                    1 '^run: error_max_turns \(error\), 9 turns' "$sum" "$T/err.jsonl"

# Two copies of one plugin, and plugin errors.
{ echo '{"type":"system","subtype":"init","cwd":"/w","plugins":[{"name":"kit-dev","path":"/a","source":"kit-dev@inline","version":"2"},{"name":"kit-dev","path":"/b","source":"kit-dev@market","version":"1"}],"plugin_errors":["bad manifest"]}'; echo "$result"; } >"$T/dup.jsonl"
t  "a plugin loaded twice is flagged"             0 'loaded more than once: kit-dev' "$sum" "$T/dup.jsonl"
t  "plugin errors are shown"                      0 '^plugin errors: .*bad manifest' "$sum" "$T/dup.jsonl"

# Not a recording: exit 2, each with its own message.
echo "hello" >"$T/text.txt"
t  "plain text isn't a recording"                 2 "isn't a stream-json recording" "$sum" "$T/text.txt"
{ echo "not json"; echo "$init"; echo "$result"; } >"$T/badfirst.jsonl"
t  "an unparsable line that isn't the last one"   2 'not a JSON object'             "$sum" "$T/badfirst.jsonl"
echo "$result" >"$T/noinit.jsonl"
t  "no init event"                                2 'no init event'                 "$sum" "$T/noinit.jsonl"
echo '[1,2]' >"$T/array.jsonl"
t  "a JSON array, not objects"                    2 'not a JSON object'             "$sum" "$T/array.jsonl"
: >"$T/empty.jsonl"
t  "an empty file"                                2 'no init event'                 "$sum" "$T/empty.jsonl"
t  "a file that doesn't exist"                    2 "can't read"                    "$sum" "$T/none.jsonl"
t  "no argument"                                  2 'usage'                         "$sum"
t  "two files"                                    2 'usage'                         "$sum" "$T/run.jsonl" "$T/cut.jsonl"
t  "an unknown flag"                              2 'usage'                         "$sum" --nope "$T/run.jsonl"

done_testing
