#!/usr/bin/env bash
# Summarize a recorded headless run (claude -p ... --output-format stream-json
# --verbose > run.jsonl) as the plain-text list of tool calls a PR's test plan needs:
# what the run loaded, each tool call in order with its outcome, and how it ended.
#
# Usage: summarize-run.sh [--full] <run.jsonl>
#   --full   don't shorten long commands and inputs (default: 200 characters each)
#
# Output (stdout), for a fenced block in the PR:
#   run: <result>, <turns> turns, $<cost>, claude <version>
#   plugins: <name> <version> (<source>) ...   # "@inline" = loaded with --plugin-dir
#   tool calls:
#     <n>  <ok | error | DENIED | no result>  <tool>  <command, skill, path, ...>
# Calls made by a sub-agent are marked "(sub-agent)". The run's working directory is
# printed as <cwd> and the home directory as ~.
#
# That shortening is a convenience, not a privacy check: a run recorded in a consuming
# repo still holds its file names and output. Before pasting a summary anywhere public,
# run scripts/scan-terms.sh on it.
#
# Exit: 0 summarized; 1 summarized, but the run ended in an error or was cut short (no
# result event); 2 the file isn't a stream-json recording (unreadable, not JSON lines,
# or no init event), or jq is missing.
set -uo pipefail

full=0 file=""
while [ $# -gt 0 ]; do
	case "$1" in
		--full) full=1; shift ;;
		-*) echo "usage: summarize-run.sh [--full] <run.jsonl>" >&2; exit 2 ;;
		*) [ -z "$file" ] || { echo "usage: summarize-run.sh [--full] <run.jsonl>" >&2; exit 2; }
		   file=$1; shift ;;
	esac
done
[ -n "$file" ] || { echo "usage: summarize-run.sh [--full] <run.jsonl>" >&2; exit 2; }
[ -r "$file" ] || { echo "✘ summarize-run: can't read $file" >&2; exit 2; }
command -v jq >/dev/null || { echo "✘ summarize-run: needs jq" >&2; exit 2; }

# -R: read raw lines and parse each one here, so a recording cut off mid-line (a killed
# run) still summarizes: an unparsable LAST line is dropped and the run counts as cut
# short. An unparsable line anywhere else means this isn't a recording.
out=$(jq -rRs --arg home "${HOME:-}" --argjson full "$full" '
def lit($from; $to): if $from == "" then . else split($from) | join($to) end;
def tidy($cwd): lit($cwd; "<cwd>") | lit($home; "~") | gsub("[\\n\\r\\t]+"; " ");
def short: if $full == 1 or length <= 200 then . else .[0:200] + "…" end;
def detail:
	.input as $i
	| if ($i | type) != "object" then ($i | tojson)
	  elif .name == "Bash" then ($i.command // "" | tostring)
	  elif .name == "Skill" then
		($i.skill // "" | tostring) + (if ($i.args // "") != "" then "  (args: \($i.args))" else "" end)
	  elif .name == "Agent" or .name == "Task" then
		"\($i.subagent_type // "agent"): \($i.description // "")"
	  elif $i.file_path then ($i.file_path | tostring)
	  elif $i.pattern then
		($i.pattern | tostring) + (if $i.path then "  in \($i.path)" else "" end)
	  else ($i | tojson) end;

[ split("\n")[] | select(test("\\S")) | (try fromjson catch "\u0000bad") ]
| (length > 0 and .[-1] == "\u0000bad") as $torn
| (if $torn then .[0:-1] else . end)
| if (map(type == "object") | all | not) then error("not stream-json: a line is not a JSON object") else . end
| (map(select(.type == "system" and .subtype == "init")) | first) as $init
| if $init == null then error("not stream-json: no init event (was --verbose passed?)") else . end
| ($init.cwd // "") as $cwd
| (if $torn then null else (map(select(.type == "result")) | last) end) as $result
| ([ .[] | select(.type == "system" and .subtype == "permission_denied") | .tool_use_id ]
   + [ ($result.permission_denials // [])[] | .tool_use_id ]) as $denied
| ([ .[] | select(.type == "user") | (.message.content // []) | if type == "array" then .[] else empty end
     | select(type == "object" and .type == "tool_result")
     | { key: (.tool_use_id // "" | tostring), value: (.is_error == true) } ] | from_entries) as $errors
| [ .[] | select(.type == "assistant") | .parent_tool_use_id as $parent
    | (.message.content // []) | if type == "array" then .[] else empty end
    | select(type == "object" and .type == "tool_use")
    | { id: (.id // "" | tostring), name: (.name // "?" | tostring), detail: detail, sub: ($parent != null) } ] as $calls
| ( if $result == null then "run: CUT SHORT (no result event)"
    else "run: \($result.subtype // "?")\(if $result.is_error == true then " (error)" else "" end), \($result.num_turns // "?") turns, $\(($result.total_cost_usd // 0) * 100 | round / 100)"
    end ) + ", claude \($init.claude_code_version // "?")",
  "plugins: " + ( [ ($init.plugins // [])[] | select(.path != "builtin")
                   | "\(.name) \(.version // "?") (\(.source // "?"))" ] | if length == 0 then "none" else join(", ") end ),
  ( ($init.plugin_errors // []) | if length > 0 then "plugin errors: \(tojson | tidy($cwd))" else empty end ),
  ( [ ($init.plugins // [])[] | select(.path != "builtin") | .name ] | group_by(.) | map(select(length > 1) | .[0])
    | if length > 0 then "⚠ loaded more than once: \(join(", ")); the trial may not have used the working-tree copy" else empty end ),
  ([ $calls[] | select(.id as $id | $denied | index($id) != null) ] | length) as $ndenied
  | "tool calls: \($calls | length)\(if $ndenied > 0 then " (\($ndenied) denied)" else "" end)",
  ( $calls | to_entries[]
    | .value as $c
    | ( if ($denied | index($c.id)) != null then "DENIED"
        elif ($errors | has($c.id) | not) then "no result"
        elif $errors[$c.id] then "error" else "ok" end ) as $outcome
    | "  \(.key + 1 | tostring | if length < 2 then " " + . else . end)  \($outcome + "         " | .[0:9])  \($c.name)\(if $c.sub then " (sub-agent)" else "" end)  \($c.detail | tidy($cwd) | short)" ),
  ( if $result == null or $result.is_error == true or (($result.subtype // "success") != "success") then "EXIT1" else empty end )
' "$file" 2>&1)
rc=$?
if [ $rc -ne 0 ]; then
	echo "✘ summarize-run: $file isn't a stream-json recording: ${out:-jq failed}" >&2
	exit 2
fi
case "$out" in
	*$'\n'EXIT1) printf '%s\n' "${out%$'\n'EXIT1}"; exit 1 ;;
	*) printf '%s\n' "$out"; exit 0 ;;
esac
