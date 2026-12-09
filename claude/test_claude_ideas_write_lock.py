#!/usr/bin/env python3
"""Tests for claude-ideas-write-lock.py: which Bash commands take a repo's
write lock. Run: python3 -I claude/test_claude_ideas_write_lock.py

Filename: ~/github/dotfiles-latest/claude/test_claude_ideas_write_lock.py
"""

import importlib.util
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.expanduser("~/github/dotfiles-private/scripts/macos/mac/obs-meeting-manager")
os.environ["CLAUDE_IDEAS_ROOT"] = REPO

spec = importlib.util.spec_from_file_location("write_lock", os.path.join(HERE, "claude-ideas-write-lock.py"))
lock = importlib.util.module_from_spec(spec)
spec.loader.exec_module(lock)


def takes_lock(command, cwd=REPO):
    if not lock.writes(command):
        return False
    return lock.in_repo({"tool_name": "Bash", "cwd": cwd, "tool_input": {"command": command}})


class CommandSubstitution(unittest.TestCase):
    """2026-12-08: X=$(cmd ~/path) counted as a script run by its path"""

    def test_readlink_in_assignment_reads(self):
        # the teleprompter idea took the lock at 12:12 with this read
        command = (
            'ls -la ~/.hammerspoon/teleprompter.lua; F=$(readlink -f ~/.hammerspoon/teleprompter.lua); '
            'echo $F; cd "$(dirname "$F")" && git rev-parse --show-toplevel && git log --oneline -6 -- "$F"'
        )
        self.assertFalse(takes_lock(command))

    def test_find_then_ffmpeg_in_tmp(self):
        # the Kovid idea waited 45 minutes on this, it only writes in /tmp
        command = (
            "D=~/Documents/youtube/scripted-videos; C=$(find $D/kovid-kitty-protocols -maxdepth 3 "
            '-name card-c01.mp4 | head -1); echo $C; cd /tmp/kovid-cmp && ffmpeg -loglevel error -y '
            '-ss 3 -i "$C" -frames:v 1 -vf scale=960:-1 kovid-card.jpg; ls /tmp/kovid-cmp'
        )
        self.assertFalse(takes_lock(command))

    def test_quoted_assignment_with_spaces_reads(self):
        # the Kovid idea waited again at 12:58 on this, after the $( ) fix
        command = (
            'A="$HOME/Library/Mobile Documents/com~apple~CloudDocs/obs-meeting-manager/scripted-videos"; '
            'ls "$A"; ls "$A/kovid-kitty-protocols/anim"; head -60 "$A/kovid-kitty-protocols/anim/README.md"'
        )
        self.assertFalse(takes_lock(command))
        self.assertTrue(takes_lock('X="a b" ./scripts/render.sh'))

    def test_backticks_and_process_substitution_read(self):
        self.assertFalse(takes_lock("V=`cat ~/x/y`; diff <(sort a/b) <(sort c/d)"))

    def test_write_inside_substitution_still_counts(self):
        self.assertTrue(takes_lock("X=$(rm -rf build)"))
        self.assertTrue(takes_lock('echo "$(git commit -m x)"'))

    def test_repo_lock_script_is_a_write(self):
        command = './scripts/issue-workflow-lock.sh --repo "$PWD" acquire --operation no-issue; git status --short'
        self.assertTrue(takes_lock(command))

    def test_cd_into_substitution_counts_as_repo(self):
        self.assertTrue(takes_lock('cd "$(dirname "$F")" && touch x', cwd="/tmp"))


class StillWrites(unittest.TestCase):
    def test_edit_in_repo(self):
        self.assertTrue(takes_lock("sed -i '' 's/a/b/' hammerspoon/teleprompter.lua"))

    def test_script_by_path(self):
        self.assertTrue(takes_lock("scripts/thumb --out x"))

    def test_heredoc_python_in_repo(self):
        self.assertTrue(takes_lock("python3 - scripts/x.py <<'EOF'\nopen('x','w')\nEOF"))


class OutsideTheRepo(unittest.TestCase):
    """2026-12-08 audit: writes that never touch the repo took its lock"""

    def test_redirect_outside_repo(self):
        self.assertFalse(takes_lock("cat > /tmp/guard.js <<'EOF'\nconst x = a > b;\nEOF"))
        self.assertFalse(takes_lock("echo '- note' >> ~/.claude/projects/x/memory/notes.md"))
        self.assertTrue(takes_lock("echo x > notes.md"))
        self.assertTrue(takes_lock("cat > hammerspoon/x.lua <<'EOF'\nreturn 1\nEOF"))

    def test_greater_than_inside_quotes(self):
        self.assertFalse(takes_lock("awk -F: '$1>15000 {print}' log.txt"))
        self.assertFalse(takes_lock('grep -E "error|retry" log.txt | head'))

    def test_heredoc_body_is_not_commands(self):
        self.assertFalse(takes_lock("cat <<'EOF' | wc -l\n</g>\n// comment\n./not-run.sh\nEOF"))

    def test_variables_set_in_the_command(self):
        self.assertFalse(takes_lock("S=/tmp/scratch; cd $S && rm -f *.png && magick a.png b.png"))
        self.assertFalse(takes_lock('A="$HOME/Library/Mobile Documents/x"; cd "$A" && sed -i \'\' s/a/b/ f.rs'))
        self.assertFalse(takes_lock("P=$(mktemp -d) && mkdir $P/x && echo '{}' > $P/x/a.json"))
        self.assertTrue(takes_lock("cd $UNKNOWN && rm -f x"))

    def test_write_commands_aimed_outside(self):
        self.assertFalse(takes_lock("mkdir -p /tmp/x && ffmpeg -y -i ~/Documents/in.mp4 /tmp/x/out.jpg"))
        self.assertFalse(takes_lock("cp scripts/x.py /tmp/x.py"))
        self.assertFalse(takes_lock("cd /tmp/k; for c in c01 c02; do ffmpeg -i $c.mp4 r-$c.jpg; done"))
        self.assertFalse(takes_lock("sips -g pixelWidth a.jpg"))
        self.assertTrue(takes_lock("cp /tmp/x.py scripts/x.py"))
        self.assertTrue(takes_lock("rm -f scripts/old.py"))
        self.assertTrue(takes_lock("ls *.tmp | xargs rm"))
        self.assertTrue(takes_lock("cd /tmp && cp a " + REPO + "/b"))

    def test_folder_runs_still_count(self):
        # scripts, interpreters and git can write anything where they run
        self.assertTrue(takes_lock("python3 - <<'EOF'\nimport subprocess\nEOF"))
        self.assertTrue(takes_lock("python3 scripts/x.py --check"))
        self.assertTrue(takes_lock("cd /tmp && git -C " + REPO + " commit -m x"))
        self.assertFalse(takes_lock("cd ~/Documents && python3 - <<'EOF'\nprint(1)\nEOF"))


class InlinePython(unittest.TestCase):
    """2026-12-09: inline Python that only read took the lock, and another idea
    waited behind it"""

    def test_reads_plist_in_tmp(self):
        # the iPhone Shortcuts idea took obs-meeting-manager's lock at 10:51 with this
        command = (
            "sqlite3 \"file:$HOME/Library/Shortcuts/Shortcuts.sqlite?mode=ro\" \"select 1;\"; "
            "for n in 'Capture idea' 'Dictate'; do python3 -I -c \"\nimport plistlib,sys\n"
            "a=plistlib.load(open(sys.argv[1],'rb'))\nprint(sys.argv[1], len(a))\" \"/tmp/sc/cur-$n.plist\"; done"
        )
        self.assertFalse(takes_lock(command))

    def test_reads_json_in_repo(self):
        # the Reddit post idea waited on this behind the iPhone idea
        command = (
            "python3 -c \"\nimport json;d=json.load(open('.claude/skills/scripted-video/videos.json'))\n"
            "v=d['videos'] if isinstance(d,dict) else d\nfor x in v:\n  if 'kovid' in json.dumps(x): "
            "print(json.dumps(x,indent=1))\n\"; cat ~/Documents/youtube/x.md"
        )
        self.assertFalse(takes_lock(command))

    def test_heredoc_that_reads(self):
        self.assertFalse(takes_lock("python3 - <<'EOF'\nimport json\nprint(json.load(open('a.json')))\nEOF"))
        self.assertFalse(takes_lock("python3 <<'EOF'\nfrom pathlib import Path\nprint(Path('a').read_text())\nEOF"))

    def test_writes_still_count(self):
        for code in [
            "open('x', 'w').write('1')",
            "open('x', mode='a')",
            "from pathlib import Path; Path('x').write_text('1')",
            "import os; os.remove('x')",
            "import os; os.makedirs('a/b')",
            "import shutil",
            "import subprocess; subprocess.run(['git', 'commit'])",
            "import meeting_manager",
            "from . import x",
            "import sys; sys.path.insert(0, 'py')",
            "exec('x')",
            "open(p, m)",
            "Path('x').open('wb')",
            "print(1",
        ]:
            with self.subTest(code=code):
                self.assertTrue(takes_lock('python3 -c "' + code + '"'))
        self.assertTrue(takes_lock("python3 - <<'EOF'\nopen('x','w')\nEOF"))
        self.assertTrue(takes_lock("python3 -m json.tool a.json"))
        self.assertTrue(takes_lock("cat x.py | python3 -"))


class OwnLock(unittest.TestCase):
    """A repo with scripts/issue-workflow-lock.sh is left to its own lock"""

    def test_hook_does_nothing(self):
        import io
        import sys
        old = (lock.LOCK, sys.stdin)
        lock.LOCK = "/nonexistent/lock"
        sys.stdin = io.StringIO('{"tool_name": "Edit", "tool_input": {"file_path": "' + REPO + '/x"}}')
        try:
            self.assertEqual(lock.main(), 0)
        finally:
            lock.LOCK, sys.stdin = old
        self.assertTrue(os.path.isfile(os.path.join(REPO, lock.OWN_LOCK)))


if __name__ == "__main__":
    unittest.main()
