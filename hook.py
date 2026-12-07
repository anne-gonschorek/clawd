#!/usr/bin/env python3
"""Claude Code hook -> Clawd's inbox. Names the chat and passes its app link, so clicking Clawd jumps there.

Usage (from ~/.claude/settings.json): python3 hook.py done   (Stop)   |   python3 hook.py needs   (Notification)
The Claude desktop app keeps one file per chat with its title and both IDs; the hook's session_id is the cliSessionId there.
Without the desktop app (Claude Code in a terminal), Clawd gets the project folder's name and no link.
"""
import json
import os
import subprocess
import sys

event = sys.argv[1] if len(sys.argv) > 1 else "done"
try:
    hook = json.load(sys.stdin)
except Exception:
    hook = {}

sid, title, link = hook.get("session_id", ""), "", ""
sessions = os.path.expanduser("~/Library/Application Support/Claude/claude-code-sessions")
if sid and os.path.isdir(sessions):
    found = subprocess.run(["grep", "-rl", "--include=local_*.json", sid, sessions], capture_output=True, text=True).stdout.splitlines()  # paths contain spaces
    for path in found:
        try:
            chat = json.load(open(path))
        except Exception:
            continue
        if chat.get("cliSessionId") == sid:
            title, link = chat.get("title", ""), "claude://claude.ai/epitaxy/" + chat.get("sessionId", "")
            break

name = (title or os.path.basename(hook.get("cwd") or os.environ.get("CLAUDE_PROJECT_DIR", "")) or "claude")[:40]
text = f'"{name}" needs you' if event == "needs" else f'done: "{name}"'
os.makedirs(os.path.expanduser("~/.claude-pet"), exist_ok=True)
with open(os.path.expanduser("~/.claude-pet/inbox"), "w") as f:
    f.write((f"chat:{link} " if link else "") + text)

