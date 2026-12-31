#!/bin/bash
# SPDX-FileCopyrightText: 2026 LibreCode coop and contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

# Open the page $1 with "dev-worker browser" and print what an agent sees.

set -euo pipefail

coproc server { sh "$(dirname "$0")/../../dev-worker" browser; }
server_process="$server_PID"

# Send the MCP request $1, with the parameters $2, and print its result.
request() {
	local answer
	jq -cn --arg method "$1" --argjson params "$2" \
		'{jsonrpc: "2.0", id: $method, method: $method, params: $params}' >&"${server[1]}"
	while IFS= read -r -t 60 answer <&"${server[0]}"; do
		if jq -e --arg id "$1" '.id == $id' <<< "$answer" > /dev/null; then
			jq -r '.error.message // empty, .result.content[]?.text' <<< "$answer"
			jq -e '.result and (.result.isError | not)' <<< "$answer" > /dev/null
			return
		fi
	done
	echo "The MCP server did not answer: $1" >&2
	return 1
}

use_tool() {
	request tools/call "$(jq -cn --arg name "$1" --argjson arguments "$2" '{name: $name, arguments: $arguments}')"
}

request initialize '{"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "probe", "version": "1"}}'
echo '{"jsonrpc": "2.0", "method": "notifications/initialized"}' >&"${server[1]}"
use_tool browser_navigate "$(jq -cn --arg url "$1" '{url: $url}')"
use_tool browser_wait_for '{"time": 3}'
use_tool browser_snapshot '{}'

# The server stops when its input closes.
exec {server[1]}>&-
wait "$server_process"
