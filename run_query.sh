#!/bin/bash
# Usage: ./run_query.sh "How many patients had glaucoma?"
# Requires: jq, curl, sqlite3, and the instruction files in the same directory.

set -e
QUESTION="${1:?Usage: $0 \"your question here\"}"
cd "$(dirname "$0")"

# ---- Step 1: Intent ----
echo "Step 1: Getting intent..."
RESP1=$(curl -s -X POST http://localhost:11434/api/chat \
  -H "Content-Type: application/json" \
  -d "$(jq -n --rawfile sys schema_and_instructions.txt --arg q "$QUESTION" \
    '{model: "llama3.1:8b", stream: false, messages: [{role: "system", content: $sys}, {role: "user", content: ("User question: " + $q)}]}')")
INTENT_JSON=$(echo "$RESP1" | jq -r '.message.content')
echo "$INTENT_JSON" > intent.json

# ---- Step 2a: Value resolution ----
echo "Step 2a: Resolving values..."
RESP2=$(curl -s -X POST http://localhost:11434/api/chat \
  -H "Content-Type: application/json" \
  -d "$(jq -n --rawfile sys value_resolver_instructions.txt --slurpfile intent intent.json \
    '{model: "llama3.1:8b", stream: false, messages: [{role: "system", content: $sys}, {role: "user", content: ("Intent from step 1:\n" + ($intent[0] | tostring) + "\n\nResolve all filter values to the exact storage format. Output only the resolved JSON.")}]}')")
RESOLVED_RAW=$(echo "$RESP2" | jq -r '.message.content')
# Extract first complete JSON object (handles prose + markdown)
RESOLVED_JSON=$(echo "$RESOLVED_RAW" | python3 -c '
import sys, json
s = sys.stdin.read()
i = s.find("{")
if i == -1:
    print(s, end="")
    sys.exit(0)
depth = 0
for j, c in enumerate(s[i:], i):
    if c == "{": depth += 1
    elif c == "}":
        depth -= 1
        if depth == 0:
            try:
                obj = json.loads(s[i:j+1])
                print(json.dumps(obj, separators=(",", ":")))
                break
            except json.JSONDecodeError:
                pass
' 2>/dev/null || echo "$RESOLVED_RAW")
echo "$RESOLVED_JSON" > resolved_intent.json
# Fallback: if extraction failed or produced invalid JSON, use intent from Step 1
if ! jq -e '.' resolved_intent.json >/dev/null 2>&1 || [ -z "$(cat resolved_intent.json | tr -d '[:space:]')" ]; then
  echo "Step 2a: Using intent as fallback (value resolver output was not valid JSON)"
  cp intent.json resolved_intent.json
fi

# ---- Step 2b: SQL generation ----
echo "Step 2b: Generating SQL..."
RESP3=$(curl -s -X POST http://localhost:11434/api/chat \
  -H "Content-Type: application/json" \
  -d "$(jq -n --rawfile sys sql_generator_instructions.txt --slurpfile intent resolved_intent.json \
    '{model: "llama3.1:8b", stream: false, messages: [{role: "system", content: $sys}, {role: "user", content: ("Resolved intent:\n" + ($intent[0] | tostring) + "\n\nGenerate the SQL for table Data. Output only the SQL.")}]}')")
SQL_RAW=$(echo "$RESP3" | jq -r '.message.content')
SQL=$(echo "$SQL_RAW" | grep -v '^```' | sed 's/^\s*//;s/\s*$//' | tr '\n' ' ' | sed 's/  */ /g')
echo "SQL: $SQL"

# ---- Step 3: Run SQL ----
echo "--- Result ---"
if [ -f data.db ]; then
  sqlite3 -header -column data.db "$SQL"
else
  echo "No data.db found. Create it first: sqlite3 data.db -cmd \".mode csv\" \".import Data.csv Data\" \"\""
fi