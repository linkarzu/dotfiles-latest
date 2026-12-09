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
- Inline Python (python3 -c "...", python3 - <<'EOF') is judged by its code,
  see python_reads(): on 2026-12-09 the iPhone Shortcuts idea took
  obs-meeting-manager's lock with a python3 -c that read a plist in /tmp, and
  the Reddit post idea waited behind it on a python3 -c that read videos.json
- A repo with its own writer lock (scripts/issue-workflow-lock.sh, which its
  AGENTS.md has every session take before its first edit) is left to that lock:
  this hook does nothing there, the two did the same job and this one also
  caught reads

Runs without CLAUDE_IDEAS_LOCK (any other Claude) do nothing.
Standard library only, it runs with the system python3.
"""

import ast
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import time

LOCK = os.environ.get("CLAUDE_IDEAS_LOCK", "")
# a repo's own writer lock: with it, this hook stays out of the way
OWN_LOCK = "scripts/issue-workflow-lock.sh"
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
    "ruby", "perl", "osascript", "sandbox-exec",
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


QUOTED = re.compile(r"'[^']*'|\"(?:\\.|[^\"\\])*\"")


def mask_quotes(text, keep=""):
    """text with what's inside quotes replaced by x, same length, so a > in
    awk '$1>5', a | in grep -E "a|b" or a space in "Mobile Documents" isn't
    read as shell syntax. keep: characters left as they are inside "..." """
    def mask(match):
        quoted = match.group(0)
        body = quoted[1:-1]
        if quoted[0] == '"' and keep:
            body = "".join(c if c in keep else "x" for c in body)
        else:
            body = "x" * len(body)
        return quoted[0] + body + quoted[-1]
    return QUOTED.sub(mask, text)


def segments(command):
    """The commands of a line: split on ; && || | and newlines outside quotes.
    A command substitution is a command of its own, even inside "...": in
    F=$(readlink -f ~/x) the command is readlink, not the ~/x the assignment
    would leave first"""
    masked = mask_quotes(command, keep="$`(")
    found, start = [], 0
    for match in re.finditer(r"&&|\|\||[;|\n`]|[$<>]\(", masked):
        found.append(command[start:match.start()])
        start = match.end()
    found.append(command[start:])
    return found


HEREDOC = re.compile(r"<<-?\s*(['\"]?)([A-Za-z_]\w*)\1")


def split_heredocs(command):
    """The command without heredoc bodies, and the bodies in the order their
    << appear. A body is text fed to a command, not commands: </g> in an SVG
    or // in Rust inside one aren't scripts run by their path"""
    lines = command.split("\n")
    kept, bodies = [], []
    i = 0
    while i < len(lines):
        kept.append(lines[i])
        for match in HEREDOC.finditer(lines[i]):
            body = []
            i += 1
            while i < len(lines) and lines[i].strip() != match.group(2):
                body.append(lines[i])
                i += 1
            bodies.append("\n".join(body))
        i += 1
    return "\n".join(kept), bodies


# > file, >> file, &> file, 2> file, >| file. Not 2>&1
REDIRECT = re.compile(r"(&>>?|\d?>>?\|?)(?!&)\s*")


def redirects(segment):
    """(segment without its redirections, the files they write)"""
    masked = mask_quotes(segment)
    targets, cuts = [], []
    for match in REDIRECT.finditer(masked):
        end = match.end()
        while end < len(masked) and not masked[end].isspace() and masked[end] not in ";|&<>)":
            end += 1
        target = segment[match.end():end].strip("'\"")
        if target and not target.startswith("/dev/"):
            targets.append(target)
        cuts.append((match.start(), end))
    for start, end in reversed(cuts):
        segment = segment[:start] + " " + segment[end:]
    return segment, targets


def argv(segment):
    """The words a segment runs, quotes removed, past assignments and wrappers"""
    text = redirects(segment)[0].strip().lstrip("({!").rstrip("&) ")
    try:
        words = shlex.split(text)
    except ValueError:
        words = text.split()
    words = [w for w in words if not re.match(r"^\d?>&\d$|^&$", w)]
    while words and (re.match(r"^\w+=", words[0]) or words[0] in WRAPPERS or words[0].startswith("-")):
        if words[0] == "command" and len(words) > 1 and words[1] in ("-v", "-V"):
            return []
        words.pop(0)
    return words


def segment_writes(segment):
    if any(re.search(p, segment) for p in WRITE_PATTERNS):
        return True
    words = argv(segment)
    word = words[0] if words else ""
    name = os.path.basename(word)
    if name in WRITE_COMMANDS or SCRIPT.search(word) or word.startswith("./"):
        return True
    # a script by its path (scripts/thumb, ~/bin/x), not a tool from PATH
    if "/" in word and not word.startswith(("/usr/", "/bin/", "/opt/homebrew/bin/")):
        return True
    return bool(redirects(segment)[1])


def writes(command):
    return any(segment_writes(s) for s in segments(split_heredocs(command)[0]))


INTERPRETERS = {"bash", "sh", "zsh", "python", "python3", "node", "deno", "lua", "ruby", "perl", "osascript"}

# commands that only change the files they name: the repo is safe when every
# one of those is outside it. The rest (git, sed -i, interpreters, scripts) can
# write anything in the folder they run in
LAST_ARG_WRITES = {"cp", "mv", "ln", "rsync", "install", "ffmpeg", "magick", "convert", "cwebp", "avifenc", "rembg"}
ALL_ARGS_WRITE = {"rm", "mkdir", "rmdir", "touch", "chmod", "chown", "tee", "truncate", "trash", "sips"}


def file_targets(words):
    """The files a plain file command writes, [] when it only reads (sips -g,
    rsync -n), None when it isn't one or names none"""
    name = os.path.basename(words[0]) if words else ""
    if name not in LAST_ARG_WRITES | ALL_ARGS_WRITE:
        return None
    args = words[1:]
    if name == "rsync" and any(re.match(r"^-[a-zA-Z]*n|^--dry-run", a) for a in args):
        return []
    targets = [args[i + 1] for i, a in enumerate(args[:-1]) if a in ("-o", "--out", "--output")]
    if targets and name in ("sips", "cwebp", "avifenc"):
        return targets
    if name == "sips":
        # sips -g only reads, sips -s without --out changes the file in place
        if not any(a in ("-s", "--setProperty", "-r", "--rotate", "-z", "--resampleHeightWidth",
                         "-Z", "--resampleHeightWidthMax", "-c", "--cropToHeightWidth") for a in args):
            return targets
    if name in LAST_ARG_WRITES:
        if args and not args[-1].startswith("-"):
            targets.append(args[-1])
    else:
        paths = [a for a in args if not a.startswith("-")]
        if name in ("chmod", "chown") and paths:
            paths = paths[1:]
        targets += paths
    # none named (xargs rm, ffmpeg ... -f null -): None, judged by its folder
    return targets or None


PYTHONS = re.compile(r"^python(3(\.\d+)?)?$")
# modules that can write anything, or run what can
PY_WRITE_MODULES = {
    "subprocess", "shutil", "multiprocessing", "pty", "ctypes", "sqlite3", "dbm", "shelve",
    "importlib", "runpy", "code", "venv", "ensurepip", "concurrent", "asyncio",
}
# methods and functions that change files, by their name. str.replace and
# list.remove are everywhere, so those only count on os (os.replace, os.remove)
PY_WRITE_CALLS = {
    "write_text", "write_bytes", "unlink", "mkdir", "makedirs", "rmdir", "removedirs", "rename",
    "renames", "touch", "symlink_to", "hardlink_to", "link_to", "chmod", "lchmod", "chown",
    "lchown", "truncate", "utime", "symlink", "link", "mkfifo", "mknod", "system", "popen",
    "startfile", "fork", "rmtree", "copyfile", "copytree", "savefig", "save", "to_csv", "to_json",
    "to_excel", "to_parquet", "writestr", "extract", "extractall", "setxattr", "removexattr",
}
PY_WRITE_OS = {"remove", "replace", "write", "open", "fdopen", "posix_spawn", "posix_spawnp"}
PY_DYNAMIC = {"exec", "eval", "compile", "__import__", "getattr", "setattr", "globals", "vars"}


def python_code(words, bodies):
    """The code an inline Python runs: python3 -c "code", or python3 - with a
    heredoc. None for a script file, -m, or stdin from somewhere else"""
    if not words or not PYTHONS.match(os.path.basename(words[0])):
        return None
    args = [a for a in words[1:] if not a.startswith("<<")]
    while args:
        arg = args.pop(0)
        if arg == "-":
            return bodies[0] if bodies else None
        if not arg.startswith("-") or arg.startswith("-m"):
            # a script file or a module
            return None
        if arg in ("-W", "-X"):
            args = args[1:]
        elif arg.startswith("-c") or (arg[1:].isalpha() and "c" in arg[1:]):
            # -c code, -ccode, -Ic code
            rest = arg[arg.index("c") + 1:]
            return rest or (args[0] if args else None)
    # python3 <<'EOF' with no argument reads the heredoc
    return bodies[0] if bodies else None


def write_mode(node, index=1):
    """Whether an open() call's mode can write: w, a, x or +, or a mode it
    can't read. index: where the mode is, 1 for open(path, mode), 0 for
    Path(path).open(mode)"""
    mode = node.args[index] if len(node.args) > index else None
    for keyword in node.keywords:
        if keyword.arg == "mode":
            mode = keyword.value
        elif keyword.arg is None:
            return True
    if mode is None:
        return False
    if isinstance(mode, ast.Constant) and isinstance(mode.value, str):
        return bool(set(mode.value) & set("wax+"))
    return True


def python_reads(words, bodies):
    """Whether an inline Python only reads files. Leans to no: code that
    doesn't parse, imports outside the standard library (a repo module can
    write) or a call that changes files, runs commands or runs code it builds"""
    code = python_code(words, bodies)
    if code is None:
        return False
    try:
        tree = ast.parse(code)
    except (SyntaxError, ValueError):
        return False
    stdlib = getattr(sys, "stdlib_module_names", None)
    if not stdlib:
        return False
    for node in ast.walk(tree):
        if isinstance(node, (ast.Import, ast.ImportFrom)):
            if isinstance(node, ast.ImportFrom) and (node.level or not node.module):
                return False
            names = [node.module] if isinstance(node, ast.ImportFrom) else [a.name for a in node.names]
            for name in names:
                top = name.split(".")[0]
                if top not in stdlib or top in PY_WRITE_MODULES:
                    return False
        elif isinstance(node, ast.Attribute) and node.attr == "path" and \
                isinstance(node.value, ast.Name) and node.value.id == "sys":
            # sys.path changes can import repo modules
            if isinstance(getattr(node, "ctx", None), ast.Store):
                return False
        elif isinstance(node, ast.Call):
            func = node.func
            if isinstance(func, ast.Name):
                if func.id in PY_DYNAMIC or func.id in PY_WRITE_CALLS:
                    return False
                if func.id == "open" and write_mode(node):
                    return False
            elif isinstance(func, ast.Attribute):
                owner = func.value.id if isinstance(func.value, ast.Name) else ""
                if func.attr in PY_WRITE_CALLS or func.attr.startswith(("exec", "spawn")):
                    return False
                if owner == "os" and func.attr in PY_WRITE_OS:
                    return False
                index = 1 if owner in ("io", "codecs", "builtins", "gzip", "bz2", "lzma") else 0
                if func.attr == "open" and write_mode(node, index):
                    return False
                # sys.path.insert / append
                if func.attr in ("insert", "append", "extend") and isinstance(func.value, ast.Attribute) \
                        and func.value.attr == "path" and isinstance(func.value.value, ast.Name) \
                        and func.value.value.id == "sys":
                    return False
    return True


def resolve(path, cur):
    path = os.path.expanduser(path.strip("'\""))
    return os.path.realpath(os.path.join(cur, path))


def inside(path, root):
    return path == root or path.startswith(root.rstrip("/") + "/")


def expand(text, env):
    """$VAR and ${VAR} from the command's own assignments or the environment,
    None when one is unknown or it holds a $( )"""
    def value(match):
        name = match.group(1) or match.group(2)
        found = env.get(name, os.environ.get(name)) if name in env or name in os.environ else None
        if found is None:
            raise KeyError(name)
        return found
    try:
        text = re.sub(r"\$\{(\w+)\}|\$(\w+)", value, text)
    except KeyError:
        return None
    return None if re.search(r"[$`]", text) else text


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


def assignments(segment, env):
    """Note VAR=value (and export VAR=value) of a segment that only assigns"""
    text = segment.strip()
    text = text[len("export "):] if text.startswith("export ") else text
    for match in re.finditer(r"""(?:^|\s)(\w+)=("[^"]*"|'[^']*'|[^\s"']*)""", text):
        raw = match.group(2)
        if raw.startswith("'"):
            env[match.group(1)] = raw.strip("'")
            continue
        found = expand(raw.strip('"'), env)
        # F=$(...) leaves F= here, its value comes from a command
        if raw == "" and re.search(re.escape(match.group(1)) + r"=\s*$", text):
            found = None
        env[match.group(1)] = os.path.expanduser(found) if found is not None else None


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
    command, bodies = split_heredocs(tool_input.get("command", ""))
    # $PWD is the folder the command is in, not the hook's
    env = {"PWD": cwd}
    # each write runs in the folder of the last cd before it, unknown (a
    # variable it can't expand) counts as the repo
    cur = cwd

    def touches(path):
        found = expand(path, env)
        if found is None:
            # r-$c.jpg: a name in this folder, whatever $c is
            dollar = path.find("$")
            if dollar <= 0 or "/" in path[dollar:] or expand(path[:dollar], env) is None:
                return True
            found = path[:dollar] + "x"
        return inside(resolve(found, cur), root)

    # writes that can't be judged by their files: searched below for a repo path
    loose = []
    # P=$(mktemp -d): P is a temp folder
    pending = None
    for segment in segments(command):
        if pending and (argv(segment) or [""])[0] == "mktemp":
            env[pending] = os.path.join(tempfile.gettempdir(), "mktemp")
            pending = None
            continue
        pending = None
        # the heredoc bodies this command reads
        mine = [bodies.pop(0) for _ in HEREDOC.finditer(segment) if bodies]
        text = segment.strip().lstrip("({!")
        if re.match(r"(cd|pushd)(\s|$)", text):
            try:
                words = shlex.split(text)
            except ValueError:
                words = text.split()
            target = next((w for w in words[1:] if not w.startswith("-")), "~")
            # empty: a $( ) split off, leaving its quotes
            found = expand(target, env) if target.strip("'\"") else None
            cur = root if found is None else resolve(found, cur)
            env["PWD"] = cur
            continue
        loop = re.match(r"\s*for\s+(\w+)\s+in\s+(.*)", segment)
        if loop:
            # for c in c01 c02: $c is a plain name, for f in /tmp/*.png: unknown
            items = loop.group(2).split()
            env[loop.group(1)] = items[0] if items and not re.search(r"[/$`*]", loop.group(2)) else None
            continue
        if ASSIGNMENTS.sub("", segment.strip()) == "" or segment.strip().startswith("export "):
            assignments(segment, env)
            last = re.search(r"(\w+)=\s*$", segment)
            pending = last.group(1) if last else None
            continue
        bare, targets = redirects(segment)
        if any(touches(t) for t in targets):
            return True
        # past its redirections, judged below by the files it names or its folder
        if not segment_writes(bare):
            continue
        words = argv(segment)
        # inline Python that only reads, wherever it runs
        if python_reads(words, mine):
            continue
        targets = file_targets(words)
        if targets is not None:
            if any(touches(t) for t in targets):
                return True
            continue
        if not words and not any(re.search(p, segment) for p in WRITE_PATTERNS):
            continue
        if inside(os.path.realpath(cur), root):
            return True
        loose.append(segment)
        loose += mine
    # or it names a path in the repo, as an argument or inside a heredoc
    # (git -C <repo> commit, open('<repo>/x', 'w'))
    text = "\n".join(loose)
    for segment in loose:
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
    if ROOT and os.path.isfile(os.path.join(os.path.expanduser(ROOT), OWN_LOCK)):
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
