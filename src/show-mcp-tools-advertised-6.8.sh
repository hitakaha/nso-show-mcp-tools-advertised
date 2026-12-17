#!/bin/bash
set -euo pipefail

# Configuration
URL="http://localhost:8080/mcp"
AUTH="admin:admin"

INIT_PAYLOAD='{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"curl-client","version":"1.0"}}}'
NOTIF_PAYLOAD='{"jsonrpc":"2.0","method":"notifications/initialized","params":{}}'
TOOLS_PAYLOAD='{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'

# 1. Initialize and capture Mcp-Session-Id header
HEADERS=$(mktemp)
trap 'rm -f "$HEADERS"' EXIT

curl -s -D "$HEADERS" -u "$AUTH" "$URL" \
  -H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -d "$INIT_PAYLOAD" > /dev/null

SESSION_ID=$(awk 'tolower($0) ~ /^mcp-session-id:/ {
    sub(/^[^:]*:[[:space:]]*/, "")
    gsub(/\r$/, "")
    print
    exit
}' "$HEADERS")

if [ -z "$SESSION_ID" ]; then
    echo "Error: Failed to retrieve Mcp-Session-Id header" >&2
    exit 1
fi

# 2. Send initialized notification
curl -s -u "$AUTH" "$URL" \
  -H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -H "Mcp-Session-Id: $SESSION_ID" \
  -d "$NOTIF_PAYLOAD" > /dev/null

# 3. Fetch tools/list using the session ID
raw_response=$(curl -s -u "$AUTH" "$URL" \
  -H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -H "Mcp-Session-Id: $SESSION_ID" \
  -d "$TOOLS_PAYLOAD")

# Handle both plain JSON and SSE ("data: {...}") responses
if echo "$raw_response" | grep -q '^data:'; then
    response=$(echo "$raw_response" | sed -n 's/^data:[[:space:]]*//p' | grep -v '^\[DONE\]' | tail -n 1)
else
    response="$raw_response"
fi

# Count total number of tools advertised
tool_count=$(echo "$response" | jq -r '.result.tools // [] | length')

# Build the report content using a variable
REPORT=""$'\n'
REPORT+="--------------------------------------------------------------------------------"$'\n'
REPORT+="Advertised MCP Tools (Detailed View)"$'\n'
REPORT+="--------------------------------------------------------------------------------"$'\n'

# Safely load names and descriptions into arrays using null-delimited safety from jq
mapfile -d '' -t tool_names < <(echo "$response" | jq -j '.result.tools[]? | (.name // "") + "\u0000"')
mapfile -d '' -t tool_descs < <(echo "$response" | jq -j '.result.tools[]? | (.description // "") + "\u0000"')

# Loop through based on the exact index count
for ((i=0; i<tool_count; i++)); do
    index=$((i + 1))
    name="${tool_names[i]:-}"
    desc="${tool_descs[i]:-}"

    # Append index and name
    REPORT+=$(printf "%-13s %d" "Tool Index:" "$index")$'\n'
    REPORT+="Tool Name:   $name"$'\n'

    # Process description respecting original hard line breaks, then fold to 62 chars
    clean_desc=$(printf '%s' "$desc" | tr '\r' '\n')

    first_desc_line=true
    while IFS= read -r raw_line || [ -n "$raw_line" ]; do
        # Native bash trim leading/trailing whitespace
        trimmed_line="${raw_line#"${raw_line%%[![:space:]]*}"}"
        trimmed_line="${trimmed_line%"${trimmed_line##*[![:space:]]}"}"

        [ -z "$trimmed_line" ] && continue

        folded_chunk=$(printf '%s\n' "$trimmed_line" | fold -s -w 62)

        while IFS= read -r chunk_line || [ -n "$chunk_line" ]; do
            if [ "$first_desc_line" = true ]; then
                REPORT+=$(printf "Description: %s" "$chunk_line")$'\n'
                first_desc_line=false
            else
                REPORT+=$(printf "             %s" "$chunk_line")$'\n'
            fi
        done <<< "$folded_chunk"
    done <<< "$clean_desc"

    REPORT+="--------------------------------------------------------------------------------"$'\n'
done

REPORT+="Total tools advertised: $tool_count"

# Output the result in the requested format
echo result '"'"$REPORT"'"'


