#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 LibreCode coop and contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Open a page with the MCP server of "dev-worker browser" and print what an agent sees."""

import json
import pathlib
import subprocess
import sys

WORKER = pathlib.Path(__file__).resolve().parents[2] / "dev-worker"
server = subprocess.Popen(["sh", WORKER, "browser"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)


def send(message):
    server.stdin.write(json.dumps({"jsonrpc": "2.0", **message}) + "\n")
    server.stdin.flush()


def request(number, method, params):
    send({"id": number, "method": method, "params": params})
    for line in server.stdout:
        answer = json.loads(line)
        if answer.get("id") == number:
            return answer["result"]
    sys.exit("The MCP server stopped")


def use_tool(number, name, arguments):
    for content in request(number, "tools/call", {"name": name, "arguments": arguments})["content"]:
        print(content.get("text", content["type"]))


request(1, "initialize", {
    "protocolVersion": "2025-06-18",
    "capabilities": {},
    "clientInfo": {"name": "probe", "version": "1"},
})
send({"method": "notifications/initialized"})
use_tool(2, "browser_navigate", {"url": sys.argv[1]})
use_tool(3, "browser_wait_for", {"time": 3})
use_tool(4, "browser_snapshot", {})
server.stdin.close()
sys.exit(server.wait(30))
