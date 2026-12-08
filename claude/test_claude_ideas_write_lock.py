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


if __name__ == "__main__":
    unittest.main()
