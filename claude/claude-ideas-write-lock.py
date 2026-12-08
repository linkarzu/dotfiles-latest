#!/usr/bin/env python3
"""PreToolUse hook: one Claude idea writes in a repo at a time.

Filename: ~/github/dotfiles-latest/claude/claude-ideas-write-lock.py

neobean's claude_ideas module (lua/config/modules/claude_ideas.lua) starts
every idea right away, even with another idea working in the same repo, and
passes this hook with --settings so only the writes take turns. Reading,
investigating and asking questions never wait.

- The first file change of a run (Edit, Write, MultiEdit, NotebookEdit, or a
  Bash command that looks like a write, see writes()) takes the repo's lock:
  the directory in CLAUDE_IDEAS_LOCK, with an "owner" file naming the session
  and the idea. It stays with that run until the run ends, Neovim removes it
  then (finish in claude_ideas.lua)
- Only a change inside the repo (CLAUDE_IDEAS_ROOT) counts, see in_repo().
  An idea of the repo that only writes elsewhere (videos in ~/Documents, its
  memory, /tmp) never takes the lock: on 2026-12-08 one held it 16 minutes
  for a `python3 -` heredoc in ~/Documents/youtube while another idea waited
  to write in the repo
- A change while another idea holds the lock waits here until it's free.
  While it waits, <lock>.wait/<session> names the holder, so Neovim shows
  "waiting to write after <idea>" on the heading. Once the lock is ours the
  call is refused once, telling Claude what the other idea committed meanwhile,
  so it re-reads before it writes over a changed file and then retries
- A lock whose run is gone (no claude process has its session id on its command
  line) is taken over
- Hooks have a timeout (3600 s in the settings), when a hook times out the
  tool runs anyway, so the wait gives up a bit before that and refuses the call

Runs without CLAUDE_IDEAS_LOCK (any other Claude) do nothing.
Standard library only, it runs with the system python3.
"""

import json
import os
import re
import shutil
import subprocess
import sys
import time

LOCK = os.environ.get("CLAUDE_IDEAS_LOCK", "")
TITLE = os.environ.get("CLAUDE_IDEAS_TITLE", "another idea")
ROOT = os.environ.get("CLAUDE_IDEAS_ROOT", "")
START_HEAD = os.environ.get("CLAUDE_IDEAS_HEAD", "")
MAX_WAIT = 3500
POLL = 2

FILE_TOOLS = {"Edit", "Write", "MultiEdit", "NotebookEdit"}

# Bash commands that change files. A miss runs without the lock, a false match
# only waits when another idea is writing, so it leans towards matching.
# Each command of a line (split on ; && || | and newlines) is judged by its
# first word, past env assignments and wrappers like sudo or xargs
WRITE_COMMANDS = {
    "rm", "mv", "cp", "mkdir", "rmdir", "touch", "ln", "chmod", "chown", "tee", "truncate",
    "dd", "patch", "unzip", "tar", "rsync", "install", "make", "trash",
    "ffmpeg", "magick", "convert", "sips", "cwebp", "avifenc", "rembg",
    # interpreters and runners can write anything
    "bash", "sh", "zsh", "python", "python3", "node", "deno", "npx", "bunx", "lua", "nvim",
    "ruby", "perl", "osascript",
}
WRAPPERS = {"sudo", "env", "xargs", "time", "nohup", "command", "exec", "nice", "timeout"}
SCRIPT = re.compile(r"\.(sh|py|js|ts|lua|rb|pl)$")
WRITE_PATTERNS = [
    r"\bgit\b[^|;&]*\s(commit|add|rm|mv|reset|checkout|switch|restore|stash|merge|rebase"
    r"|cherry-pick|revert|apply|am|pull|clean|worktree|tag|init)\b",
    r"\b(sed|perl|ruby)\b[^|;&]*\s-i",
    r"\b(npm|pnpm|yarn|bun|pip3?|uv|cargo|go|brew)\s+(install|i|add|remove|uninstall|build"
    r"|run|sync|update|upgrade)\b",
    r"-exec(dir)?\s+(rm|mv|cp|sed|chmod)\b|\s-delete\b",
]
# redirections that don't write a file
HARMLESS_REDIRECTS = re.compile(r"(\d?>>?|&>>?)\s*/dev/null|\d?>&\d|<<-?\s*['\"]?\w+['\"]?")


# leading VAR=value words, a quoted value can hold spaces: in
# A="$HOME/Library/Mobile Documents/x"; ls "$A" nothing runs before ls
ASSIGNMENTS = re.compile(r"""^(\s*\w+=("[^"]*"|'[^']*'|[^\s"']+)*)+\s*""")


def command_words(segment):
    return ASSIGNMENTS.sub("", segment.strip().lstrip("({!")).split()


def first_word(segment):
    words = command_words(segment)
    while words and (re.match(r"^\w+=", words[0]) or words[0] in WRAPPERS or words[0].startswith("-")):
        words.pop(0)
    return words[0] if words else ""


def segments(command):
    # a command substitution is a command of its own: in F=$(readlink -f ~/x)
    # the command is readlink, not the ~/x the assignment would leave first
    return re.split(r"&&|\|\||[;|\n`]|[$<>]\(", command)


def segment_writes(segment):
    if any(re.search(p, segment) for p in WRITE_PATTERNS):
        return True
    word = first_word(segment)
    name = os.path.basename(word)
    if name in WRITE_COMMANDS or SCRIPT.search(word) or word.startswith("./"):
        return True
    # a script by its path (scripts/thumb, ~/bin/x), not a tool from PATH
    if "/" in word and not word.startswith(("/usr/", "/bin/", "/opt/homebrew/bin/")):
        return True
    return ">" in HARMLESS_REDIRECTS.sub("", segment)


def writes(command):
    return any(segment_writes(s) for s in segments(command))


INTERPRETERS = {"bash", "sh", "zsh", "python", "python3", "node", "deno", "lua", "ruby", "perl", "osascript"}


def resolve(path, cur):
    path = os.path.expanduser(path.strip("'\""))
    return os.path.realpath(os.path.join(cur, path))


def inside(path, root):
    return path == root or path.startswith(root.rstrip("/") + "/")


def program_words(segment):
    """The words naming what a segment runs (the command, an interpreter's
    script): a repo script that writes in ~/Documents doesn't write the repo"""
    words = command_words(segment)
    while words and (re.match(r"^\w+=", words[0]) or words[0] in WRAPPERS or words[0].startswith("-")):
        words.pop(0)
    if not words:
        return []
    found = [words[0]]
    if os.path.basename(words[0]) in INTERPRETERS:
        for word in words[1:]:
            if not word.startswith("-"):
                found.append(word)
                break
    return found


def in_repo(event):
    """Whether this call can change a file inside the repo. Leans to yes: a
    miss lets two ideas write the repo at once, a false yes only waits"""
    if not ROOT:
        return True
    root = os.path.realpath(os.path.expanduser(ROOT))
    cwd = event.get("cwd") or root
    tool_input = event.get("tool_input") or {}
    if event.get("tool_name") != "Bash":
        path = tool_input.get("file_path") or tool_input.get("notebook_path")
        return not path or inside(resolve(path, cwd), root)
    command = tool_input.get("command", "")
    # each write runs in the folder of the last cd before it
    cur = cwd
    for segment in segments(command):
        words = segment.strip().lstrip("({!").split()
        if words and words[0] in ("cd", "pushd"):
            target = next((w for w in words[1:] if not w.startswith("-")), "~")
            # a folder in a variable or a $( ) (split off, leaving a bare quote)
            # could be the repo
            dynamic = re.search(r"[$`]", target) or not target.strip("'\"")
            cur = root if dynamic else resolve(target, cur)
            continue
        if segment_writes(segment) and inside(os.path.realpath(cur), root):
            return True
    # or it names a path in the repo, as an argument, a redirect or inside a
    # heredoc (git -C <repo> commit, cp x <repo>/y, open('<repo>/x', 'w'))
    text = command
    for segment in segments(command):
        for word in program_words(segment):
            if inside(resolve(word, cwd), root):
                text = text.replace(word, " ", 1)
    home = os.path.expanduser("~")
    forms = set()
    for form in (root, os.path.expanduser(ROOT).rstrip("/")):
        forms.add(form)
        if form.startswith(home + "/"):
            forms |= {"~" + form[len(home):], "$HOME" + form[len(home):]}
    return any(form in text for form in forms)


def owner():
    """(session, title) of the lock's holder, None when there's no lock"""
    try:
        with open(os.path.join(LOCK, "owner")) as f:
            lines = f.read().splitlines()
    except FileNotFoundError:
        if not os.path.isdir(LOCK):
            return None
        lines = []
    return (lines[0] if lines else "", lines[1] if len(lines) > 1 else "another idea")


def alive(session):
    if not session:
        # mkdir done, owner not written yet: give it a moment
        try:
            return time.time() - os.stat(LOCK).st_mtime < 30
        except FileNotFoundError:
            return False
    found = subprocess.run(["pgrep", "-f", "--", session], capture_output=True)
    return found.returncode == 0


def take(session):
    try:
        os.makedirs(os.path.dirname(LOCK), exist_ok=True)
        os.mkdir(LOCK)
    except FileExistsError:
        return False
    with open(os.path.join(LOCK, "owner"), "w") as f:
        f.write(session + "\n" + TITLE + "\n")
    return True


def git(*args):
    out = subprocess.run(["git", "-C", ROOT, *args], capture_output=True, text=True)
    return out.stdout.strip() if out.returncode == 0 else ""


def changes_since_start():
    if not ROOT or not START_HEAD:
        return ""
    parts = []
    commits = git("log", "--oneline", "--no-decorate", START_HEAD + "..HEAD")
    if commits:
        parts.append("Commits since your run started:\n" + commits)
        files = git("diff", "--name-only", START_HEAD, "HEAD")
        if files:
            parts.append("Files they changed:\n" + files)
    dirty = git("status", "--porcelain")
    if dirty:
        parts.append("Uncommitted changes in the repo now:\n" + dirty)
    return "\n\n".join(parts)


def main():
    if not LOCK:
        return 0
    try:
        event = json.load(sys.stdin)
    except ValueError:
        return 0
    tool = event.get("tool_name", "")
    session = event.get("session_id", "")
    if tool == "Bash":
        if not writes((event.get("tool_input") or {}).get("command", "")):
            return 0
    elif tool not in FILE_TOOLS:
        return 0
    if not in_repo(event):
        return 0

    wait_file = None
    waited_for = None
    start = time.time()
    try:
        while True:
            held = owner()
            if held is None:
                if take(session):
                    break
                continue
            if held[0] == session:
                return 0
            if not alive(held[0]):
                shutil.rmtree(LOCK, ignore_errors=True)
                continue
            waited_for = held[1]
            if wait_file is None:
                wait_dir = LOCK + ".wait"
                os.makedirs(wait_dir, exist_ok=True)
                wait_file = os.path.join(wait_dir, session)
            with open(wait_file, "w") as f:
                f.write(waited_for + "\n")
            # claude went away (the run was stopped): stop waiting with it
            if os.getppid() == 1:
                return 0
            if time.time() - start > MAX_WAIT:
                print(
                    f"The write lock of this repo is still held by the idea '{waited_for}' after "
                    f"{int((time.time() - start) / 60)} minutes, so this call did not run. Don't change "
                    "files in this run: finish what only reads, then end with "
                    '"Result: Pending: <what\'s left>".',
                    file=sys.stderr,
                )
                return 2
            time.sleep(POLL)
    finally:
        if wait_file:
            try:
                os.remove(wait_file)
            except FileNotFoundError:
                pass

    if waited_for is None:
        return 0
    waited = int(time.time() - start)
    msg = (
        f"This call did not run: the idea '{waited_for}' was writing in this repo, so it waited "
        f"{waited // 60}:{waited % 60:02d} for the write lock. The lock is yours now, until your run ends."
    )
    changed = changes_since_start()
    if changed:
        msg += "\n\n" + changed
    msg += (
        "\n\nRe-read anything you planned from that may have changed, then make the call again "
        "(adjusted if needed). It won't wait this time."
    )
    print(msg, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
