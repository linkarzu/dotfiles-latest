#!/usr/bin/env python3
"""MCP server that connects a background Claude run to the Neovim that started it.

Filename: ~/github/dotfiles-latest/claude/claude-ideas-mcp.py

neobean's claude_ideas module (lua/config/modules/claude_ideas.lua) runs
`claude -p` for an idea (an H2 section of the daily note) and passes this
server in --mcp-config. Claude reaches the user and the open note only through
these tools:

- ask_user: questions shown as boxes in Neovim (AskUserQuestion is disabled,
  print mode has nobody to answer it)
- permission_prompt: the --permission-prompt-tool, Allow/Deny boxes
- read_note / edit_note_section / append_to_note_section /
  rename_section_heading: the note is edited in the Neovim buffer, not on
  disk, so the user can keep typing in it. Edits go to Claude's own section, or with
  section to one of the user's own H2s (no hidden claude line); other ideas'
  sections are refused (target_section in claude_ideas.lua)

Each call is one JSON line to the Unix socket in CLAUDE_IDEAS_SOCK, answered
by one JSON line. Questions and permissions wait until the user answers.
Standard library only, it runs with the system python3.
"""

import json
import os
import socket
import sys

SOCK = os.environ.get("CLAUDE_IDEAS_SOCK", "")
IDEA = os.environ.get("CLAUDE_IDEAS_IDEA", "")

QUESTION_SCHEMA = {
    "type": "object",
    "properties": {
        "question": {
            "type": "string",
            "description": (
                "The full question, ending with a question mark. Markdown, shown in color: steps as"
                " - bullets (nested two spaces when needed), names, values and buttons in `inline code`"
            ),
        },
        "header": {"type": "string", "description": "Very short label, at most 12 characters"},
        "options": {
            "type": "array",
            "minItems": 2,
            "maxItems": 4,
            "items": {
                "type": "object",
                "properties": {
                    "label": {"type": "string", "description": "1-5 words"},
                    "description": {"type": "string", "description": "What choosing it means"},
                },
                "required": ["label", "description"],
            },
            "description": "Put a recommended option first and end its label with (Recommended). The user can always type their own answer instead.",
        },
        "multiSelect": {"type": "boolean", "default": False},
    },
    "required": ["question", "header", "options"],
}

TOOLS = [
    {
        "name": "ask_user",
        "description": (
            "Ask the user questions in their editor and wait for the answers. Use it whenever "
            "you need a decision only the user can make. 1-4 questions, each self-contained."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {"questions": {"type": "array", "minItems": 1, "maxItems": 4, "items": QUESTION_SCHEMA}},
            "required": ["questions"],
        },
    },
    {
        "name": "permission_prompt",
        "description": "Asks the user to allow or deny a tool call. Used by Claude Code itself, do not call it.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "tool_name": {"type": "string"},
                "input": {"type": "object"},
                "tool_use_id": {"type": "string"},
            },
            "required": ["tool_name", "input"],
        },
    },
    {
        "name": "read_note",
        "description": (
            "Read your section of the daily note as it is right now in the user's editor, "
            "with line numbers. whole_note=true returns the whole note instead (read only)."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {"whole_note": {"type": "boolean", "default": False}},
        },
    },
    {
        "name": "edit_note_section",
        "description": (
            "Replace text in your section of the note (below its heading, above its Claude log), "
            "or in the user's own H2 named in section, like the Edit tool. old_string must appear "
            "exactly once in the section. In your own section old_string must not include any @claude "
            "line. In the user's own H2 it can: delete the request's whole bullet and put your answer "
            "in its place, new_string can't have an @claude line. To add text, use append_to_note_section."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "old_string": {"type": "string"},
                "new_string": {"type": "string"},
                "section": {
                    "type": "string",
                    "description": (
                        "Leave it out for your own section. To change one of the user's own H2s instead"
                        " (one with no hidden '<!-- claude ... -->' line, like a guide), its heading text"
                        " without the '## '. Another idea's section is refused"
                    ),
                },
            },
            "required": ["old_string", "new_string"],
        },
    },
    {
        "name": "append_to_note_section",
        "description": (
            "Add text to your section's body (above its Claude log). Text that starts with a ### heading "
            "goes above the section's first H3, so reports run newest first; other text goes at the end. "
            "With section (one of the user's own H2s), the text always goes at its end."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "text": {"type": "string"},
                "section": {
                    "type": "string",
                    "description": (
                        "Leave it out for your own section. To change one of the user's own H2s instead"
                        " (one with no hidden '<!-- claude ... -->' line, like a guide), its heading text"
                        " without the '## '. Another idea's section is refused"
                    ),
                },
            },
            "required": ["text"],
        },
    },
    {
        "name": "rename_section_heading",
        "description": (
            "Rename your section's H2 heading, only when the user asks for it or the heading is a placeholder. "
            "title is the new heading text, without the '## '."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {"title": {"type": "string"}},
            "required": ["title"],
        },
    },
]


def ask_neovim(method, params):
    """Send one request to Neovim and wait for its answer."""
    if not SOCK:
        raise RuntimeError("CLAUDE_IDEAS_SOCK is not set, this server only runs from Neovim")
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as conn:
        conn.connect(SOCK)
        conn.sendall((json.dumps({"idea": IDEA, "method": method, "params": params}) + "\n").encode())
        buf = b""
        while not buf.endswith(b"\n"):
            chunk = conn.recv(65536)
            if not chunk:
                raise RuntimeError("Neovim closed the connection (was the note or Neovim closed?)")
            buf += chunk
    reply = json.loads(buf)
    if reply.get("error"):
        raise RuntimeError(reply["error"])
    return reply.get("result")


def call_tool(name, args):
    if name == "permission_prompt":
        # Claude Code reads the decision from the text content as JSON
        decision = ask_neovim("permission", {"tool_name": args.get("tool_name"), "input": args.get("input", {})})
        if decision.get("allow"):
            return json.dumps({"behavior": "allow", "updatedInput": args.get("input", {})})
        return json.dumps({"behavior": "deny", "message": decision.get("message") or "The user denied this."})
    if name == "ask_user":
        questions = args.get("questions")
        if not isinstance(questions, list) or not questions:
            raise RuntimeError('questions must be a non-empty array of {question, header, options} objects')
        for q in questions:
            options = q.get("options") if isinstance(q, dict) else None
            if not isinstance(q, dict) or not q.get("question") or not isinstance(options, list) or len(options) < 2:
                raise RuntimeError("each question needs a question text and 2-4 options with label and description")
        answers = ask_neovim("ask", {"questions": questions})
        return "\n".join(f"{q}: {a}" for q, a in answers.items()) or "The user gave no answer."
    if name == "read_note":
        return ask_neovim("read", {"whole_note": bool(args.get("whole_note"))})
    if name == "edit_note_section":
        return ask_neovim("edit", args)
    if name == "append_to_note_section":
        return ask_neovim("append", {"text": args.get("text", ""), "section": args.get("section", "")})
    if name == "rename_section_heading":
        return ask_neovim("rename", {"title": args.get("title", "")})
    raise RuntimeError(f"Unknown tool: {name}")


def reply(msg_id, result=None, error=None):
    out = {"jsonrpc": "2.0", "id": msg_id}
    if error is not None:
        out["error"] = error
    else:
        out["result"] = result
    sys.stdout.write(json.dumps(out) + "\n")
    sys.stdout.flush()


def main():
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        msg = json.loads(line)
        method = msg.get("method")
        msg_id = msg.get("id")
        if msg_id is None:
            continue  # notifications need no answer
        if method == "initialize":
            reply(
                msg_id,
                {
                    "protocolVersion": msg.get("params", {}).get("protocolVersion", "2025-06-18"),
                    "capabilities": {"tools": {}},
                    "serverInfo": {"name": "ideas", "version": "1"},
                },
            )
        elif method == "tools/list":
            reply(msg_id, {"tools": TOOLS})
        elif method == "tools/call":
            params = msg.get("params", {})
            try:
                text = call_tool(params.get("name"), params.get("arguments") or {})
                reply(msg_id, {"content": [{"type": "text", "text": text}]})
            except Exception as exc:  # the error goes back to Claude as the tool result
                reply(msg_id, {"content": [{"type": "text", "text": f"Error: {exc}"}], "isError": True})
        elif method == "ping":
            reply(msg_id, {})
        else:
            reply(msg_id, error={"code": -32601, "message": f"Method not found: {method}"})


if __name__ == "__main__":
    main()
