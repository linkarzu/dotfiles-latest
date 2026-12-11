# Custom tab bar that draws the current kitty session name once, before the
# first tab, instead of repeating it in every tab title
# Requires "tab_bar_style custom" in kitty.conf
# https://github.com/kovidgoyal/kitty/issues/8911#issuecomment-4806908910

import math
import os
import re
import traceback

from kitty.fast_data_types import Screen, get_boss, get_options, os_window_font_size
from kitty.tab_bar import (
    DrawData,
    ExtraData,
    TabBarData,
    as_rgb,
    color_as_int,
    draw_tab_with_powerline,
    powerline_symbols,
)


# Claude Code and OpenCode status dots, read from the user vars that
# claude/hooks/sketchybar-status.sh and opencode/plugins/sketchybar-status.ts
# set on their kitty window, the same ones the SketchyBar opencode item shows.
# neobean's claude_ideas.lua sets claude_ideas_* on Neovim's window for the
# Claude runs it starts from the daily note (its own prefix, so
# watchers/claude_attention.py doesn't treat Neovim as a Claude window).
# Colors are palette slots so they follow the active colorscheme and match
# SketchyBar, red is linkarzu_color11, green 02 and blue 03
# The most urgent state across the tab's windows wins, with a count when more
# than one window is in it
agent_states = (
    # (state, glyph, palette color)
    ("needs_you", "●", "color1"),
    ("error", "✗", "color1"),
    ("done", "●", "color2"),
    # nf-fa-circle_half_stroke: ◐ isn't in JetBrainsMono Nerd Font, its
    # fallback font drew it lower than ●
    ("working", "\uf042", "color6"),
)
agent_prefixes = ("claude", "opencode", "claude_ideas")


def agent_state(user_vars: dict[str, str]) -> str:
    for prefix in agent_prefixes:
        waiting = user_vars.get(f"{prefix}_waiting", "0") not in ("", "0")
        reason = user_vars.get(f"{prefix}_reason", "none")
        if waiting and reason in ("permission", "question"):
            return "needs_you"
        if waiting and reason in ("error", "done"):
            return reason
    for prefix in agent_prefixes:
        if user_vars.get(f"{prefix}_busy", "0") not in ("", "0"):
            return "working"
    return ""


def agent_dot(tab_id: int, fmt) -> str:
    tab = get_boss().tab_for_id(tab_id)
    if tab is None:
        return ""
    states = [agent_state(w.user_vars) for w in tab]
    for state, glyph, color in agent_states:
        count = states.count(state)
        if count:
            label = glyph if count == 1 else f"{glyph}{count}"
            return f"{getattr(fmt.fg, color)}{label}{fmt.fg.tab} "
    return ""


# How many Claude ideas in my notes ended "Result: Pending: ...", from the
# claude_ideas_pending user var neobean's claude_ideas.lua sets on Neovim's
# window, drawn as a filled circle with the number in it (❷, one cell, the
# size of the status dot) in yellow, after the status dot on Neovim's tab,
# a space on each side. Up to 9, from 10 it's the plain number in yellow:
# ⓫ to ⓴ aren't in JetBrainsMono, the fallback font squeezed the two digits
# into one cell and they couldn't be read. A block or pill background was too
# big for the tab. Yellow is linkarzu_color12 (DiagnosticWarn in
# Neovim), read from the active
# colorscheme since kitty's own yellow slot (color3) is linkarzu_color05,
# a lime. Read again only when the colorscheme file changes
colorscheme_file = os.path.expanduser("~/github/dotfiles-latest/colorscheme/active/active-colorscheme.sh")
pending_yellow = {"mtime": None, "color": "_f1fc79"}


def yellow() -> str:
    try:
        mtime = os.path.getmtime(colorscheme_file)
        if mtime != pending_yellow["mtime"]:
            with open(colorscheme_file) as f:
                found = re.search(r"^linkarzu_color12=#?([0-9a-fA-F]{6})", f.read(), re.M)
            pending_yellow["mtime"] = mtime
            pending_yellow["color"] = "_" + found.group(1).lower() if found else "_f1fc79"
    except OSError:
        pass
    return pending_yellow["color"]


def pending_circle(tab_id: int, fmt) -> str:
    tab = get_boss().tab_for_id(tab_id)
    if tab is None:
        return ""
    count = 0
    for w in tab:
        try:
            count = max(count, int(w.user_vars.get("claude_ideas_pending", "0") or 0))
        except ValueError:
            pass
    if not count:
        return ""
    # ❶ to ❾ (U+2776), two digits in one cell are too small to read
    glyph = chr(0x2775 + count) if count <= 9 else str(count)
    return f"{getattr(fmt.fg, yellow())}{glyph}{fmt.fg.tab} "


# Logo drawn after the title of a tab running one of these programs, the
# agent status dot goes on the left so the logo goes on the right. The Claude
# glyph (cod-claude) and its orange are the ones the SketchyBar Claude usage
# item uses, the Neovim one is nf-linux-neovim in Neovim's green, ssh gets
# nf-fa-server in grey
program_glyphs = {
    # exe: (glyph, color)
    "claude": ("", "_d97757"),
    "nvim": ("", "_57a143"),
    "ssh": ("", "_a0a0a0"),
}


def program_glyph(exe: str, fmt) -> str:
    if exe not in program_glyphs:
        return ""
    glyph, color = program_glyphs[exe]
    return f" {getattr(fmt.fg, color)}{glyph}{fmt.fg.tab}"


# Called for {custom} in tab_title_template, shows the running program (nvim,
# lazygit, btop), or the last dir of the active window's cwd when sitting at
# the zsh prompt, after the agent status dot and before the program's logo
# tab.active_exe is the newest foreground process, which is a helper the
# program spawned (Claude Code runs caffeinate while it works), so the oldest
# one is used, that's the program that was launched. An empty exe or an error
# falls back to the dir, so the title is never blank
def draw_title(data: dict) -> str:
    wd = data["tab"].active_wd.rsplit("/", 1)[-1]
    try:
        tab = get_boss().tab_for_id(data["tab_id"])
        exe = os.path.basename((tab and tab.get_exe_of_active_window(oldest=True)) or "")
        name = wd if exe.lstrip("-") in ("", "zsh") else exe
        dots = agent_dot(data["tab_id"], data["fmt"]) + pending_circle(data["tab_id"], data["fmt"])
        return dots + name + program_glyph(exe, data["fmt"])
    except Exception:
        # Logged so the cause can be found
        with open(os.path.expanduser("~/.cache/kitty-tab-bar.log"), "a") as f:
            traceback.print_exc(file=f)
        return wd


# Session name background by session, palette slots so they follow the
# colorscheme: daily-work orange (linkarzu_color08), daily-private pink
# (linkarzu_color05), every other session purple (color4)
session_colors = {
    "daily-work": "color8",
    "daily-private": "color5",
}


def current_session_name(os_window_id: int) -> str:
    tm = get_boss().os_window_map.get(os_window_id)
    if tm is None:
        return ""
    tab = tm.active_tab
    if tab is None:
        return ""
    return tab.active_session_name or tab.created_in_session_name


# Zoom level of the OS window, its current font size against font_size in
# kitty.conf, empty at 100% so it only shows after zooming with
# change_font_size. Changing the font size resizes the window, which redraws
# the tab bar, so this stays up to date
def zoom_label(os_window_id: int) -> str:
    default = get_options().font_size
    current = os_window_font_size(os_window_id)
    if not default or not current:
        return ""
    zoom = round(current / default * 100)
    return "" if zoom == 100 else f"{zoom}%"


# Draws text at a fraction of the font size with the text sizing protocol
# (OSC 66). screen.draw has no way to set the size, so the escape code is fed
# through the screen's parser. Without w every character gets a full cell and
# the smaller glyphs end up spaced out, so the whole text goes in one block
# just wide enough for it, w maxes out at 7 cells, plenty for a zoom level.
# Aligned to the top of the cell like a superscript, the protocol has no
# baseline alignment, centered it floated just above the line the full size
# text sits on and at the bottom it sank below it
# https://sw.kovidgoyal.net/kitty/text-sizing-protocol/
def draw_small(screen: Screen, text: str, num: int = 3, den: int = 5) -> None:
    width = min(7, math.ceil(len(text) * num / den))
    data = memoryview(f"\x1b]66;n={num}:d={den}:w={width}:v=0;{text}\x07".encode())
    while data:
        dest = screen.test_create_write_buffer()
        data = data[screen.test_commit_write_buffer(data, dest):]
        screen.test_parse_written_data()


def draw_tab(
    draw_data: DrawData,
    screen: Screen,
    tab: TabBarData,
    before: int,
    max_tab_length: int,
    index: int,
    is_last: bool,
    extra_data: ExtraData,
) -> int:
    # Draw the session name once, before the first tab, with the zoom level
    # next to it when it isn't 100%
    if index == 1:
        sess_name = current_session_name(draw_data.os_window_id)
        zoom = zoom_label(draw_data.os_window_id)
        if sess_name or zoom:
            orig = (screen.cursor.fg, screen.cursor.bg, screen.cursor.bold, screen.cursor.italic)
            tab_bg = orig[1]
            # color4 (linkarzu_color04) as the background, with the terminal
            # background (linkarzu_color10) as the text color on top. The
            # work and private daily notes get their own color so I can tell
            # them apart at a glance
            sess_color = session_colors.get(sess_name, "color4")
            sess_bg = as_rgb(color_as_int(getattr(get_options(), sess_color)))
            screen.cursor.fg = as_rgb(color_as_int(draw_data.default_bg))
            screen.cursor.bg = sess_bg
            screen.cursor.bold = True
            screen.cursor.italic = False
            screen.draw(" ")
            if sess_name:
                screen.draw(sess_name)
            # Digits are as tall as capitals, so at full size the zoom level
            # looks bigger than the lowercase session name, draw it smaller.
            # It goes right after the session name, the glyphs' own spacing
            # is enough of a gap, and the space after it is drawn small too
            if zoom:
                draw_small(screen, f"{zoom} ")
            else:
                screen.draw(" ")
            # draw_tab_with_powerline only pads and opens a tab that starts at
            # column 0, so open the first tab here with a powerline arrow and a
            # space, otherwise it starts with a flat edge and no padding
            screen.cursor.bold = False
            screen.cursor.fg = sess_bg
            screen.cursor.bg = tab_bg
            screen.draw(powerline_symbols.get(draw_data.powerline_style, ("", ""))[0])
            screen.draw(" ")
            screen.cursor.fg, screen.cursor.bg, screen.cursor.bold, screen.cursor.italic = orig
            # Don't count the session name against the first tab's max length,
            # otherwise its title gets truncated with … when many tabs are open
            before = screen.cursor.x

    end = draw_tab_with_powerline(
        draw_data, screen, tab, before, max_tab_length, index, is_last, extra_data
    )
    # An inactive tab closes with a powerline arrow drawn in its tab background
    # when the next tab is the active one or when it's the last tab.
    # inactive_tab_background matches the transparent window background, so
    # only the dark arrow glyph shows. The active tab's green arrow and the
    # soft separator between two inactive tabs are visible, so those are kept
    if tab.is_active:
        return end
    default_bg = as_rgb(color_as_int(draw_data.default_bg))
    if extra_data.next_tab is None:
        # Last tab, blank the arrow out
        screen.cursor.x = end - 1
        screen.cursor.bg = default_bg
        screen.draw(" ")
    elif extra_data.next_tab.is_active:
        # Next tab is the active one, draw the inverse of the arrow in the
        # active tab's background instead (kitty draws U+E0D7 pixel exact),
        # the green tab then opens with a transparent notch instead of a dark
        # one, then redraw the space kitty puts after the separator, it pads
        # the active tab's title and is drawn in its background
        next_tab_bg = as_rgb(draw_data.tab_bg(extra_data.next_tab))
        screen.cursor.x = end - 1
        screen.cursor.fg = next_tab_bg
        screen.cursor.bg = default_bg
        screen.draw("")
        if end < screen.columns:
            screen.cursor.bg = next_tab_bg
            screen.draw(" ")
    return end
