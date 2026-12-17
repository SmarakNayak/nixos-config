#!/usr/bin/env python3
"""Minimal local approval webhook for `nono proxy`.

Listens on a Unix domain socket, receives JSON approval requests from nono
(for `endpoint_policy.approve` rules and unlisted hosts), prompts the user
with wofi, and replies with {"decision": "allow" | "deny"}.

Always fails closed ("deny") if headless, dismissed, or timed out.
"""

import http.server
import json
import os
import socketserver
import subprocess
import sys

SOCKET_PATH = sys.argv[1]
WOFI_BIN = sys.argv[2]
NOTIFY_BIN = sys.argv[3]


def format_prompt(req: dict) -> str:
    if req.get("capability_type") == "endpoint":
        return f"Allow {req.get('method')} {req.get('upstream')}{req.get('path')}?"
    return f"Allow {req.get('host')}:{req.get('port')}?"


def ask_user(prompt: str) -> str:
    if not os.environ.get("WAYLAND_DISPLAY"):
        return "deny"

    subprocess.run(
        [NOTIFY_BIN, "-u", "critical", "nono approval", prompt],
        check=False,
    )
    result = subprocess.run(
        [WOFI_BIN, "--dmenu", "--lines", "4", "--prompt", prompt],
        input="Deny\nAllow once\nAllow for session\nDeny for session\n",
        text=True,
        capture_output=True,
        timeout=55,
    )
    choices = {
        "Allow once": "allow",
        "Allow for session": "allow_session",
        "Deny for session": "deny_session",
    }
    if result.returncode == 0:
        return choices.get(result.stdout.strip(), "deny")
    return "deny"


class Handler(http.server.BaseHTTPRequestHandler):
    def do_POST(self) -> None:
        length = int(self.headers.get("Content-Length", 0))
        payload = json.loads(self.rfile.read(length))
        prompt = format_prompt(payload.get("request", {}))

        decision = ask_user(prompt)
        body = json.dumps({"decision": decision}).encode()

        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_args) -> None:
        pass


if __name__ == "__main__":
    os.umask(0o177)  # socket created mode 0600
    socketserver.UnixStreamServer(SOCKET_PATH, Handler).serve_forever()
