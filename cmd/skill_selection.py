import curses
import os
from pathlib import Path
import re
import subprocess
import sys
from unicodedata import east_asian_width


GROUPS = ("standard", "mattpocock", "pstack")


def menu_colors():
    accent, checked = curses.A_BOLD, curses.A_BOLD
    if curses.has_colors() and "NO_COLOR" not in os.environ:
        try:
            curses.use_default_colors()
            curses.init_pair(1, curses.COLOR_CYAN, -1)
            curses.init_pair(2, curses.COLOR_GREEN, -1)
            accent |= curses.color_pair(1)
            checked |= curses.color_pair(2)
        except curses.error:
            pass
    return accent, checked


def draw_menu(screen, selected, cursor, accent, checked):
    normal, bold, dim = curses.A_NORMAL, curses.A_BOLD, curses.A_DIM
    rows = [
        [("  インストールするスキル", accent)],
        [(f"  {len(selected)} / {len(GROUPS)} グループを選択中", dim)],
        [],
    ]
    for index, group in enumerate(GROUPS):
        focused = index == cursor
        label = bold | curses.A_UNDERLINE if focused else normal
        rows.append([
            ("  › " if focused else "    ", accent),
            ("[✓] " if group in selected else "[ ] ", checked if group in selected else dim),
            (f"nozimin:{group}:*", label),
        ])
    submitting = cursor == len(GROUPS)
    active_row = len(rows) + 1 if submitting else cursor + 3
    rows.extend((
        [],
        [("  › " if submitting else "    ", accent),
         ("  submit  ", accent | (curses.A_REVERSE if submitting else normal))],
        [],
        [("  ↑↓ 移動   Space 選択切替   Enter 決定   q キャンセル", dim)],
    ))

    height, width = screen.getmaxyx()
    visible_rows = max(0, height - 1)
    first = max(0, active_row - visible_rows + 1)
    screen.erase()
    for y, segments in enumerate(rows[first:first + visible_rows]):
        x = 0
        for text, style in segments:
            end = x
            for index, char in enumerate(text):
                end += 2 if east_asian_width(char) in ("F", "W") else 1
                if end >= width:
                    screen.addstr(y, x, text[:index], style)
                    break
            else:
                screen.addstr(y, x, text, style)
                x = end
                continue
            break
    screen.refresh()


def menu(screen, initial_groups):
    selected = set(filter(None, initial_groups.split(",")))
    cursor = 0
    screen.keypad(True)
    try:
        curses.curs_set(0)
    except curses.error:
        pass
    accent, checked = menu_colors()
    while True:
        draw_menu(screen, selected, cursor, accent, checked)
        key = screen.getch()
        if key in (ord("q"), 27):
            return None
        if key in (curses.KEY_UP, ord("k")):
            cursor = (cursor - 1) % (len(GROUPS) + 1)
        elif key in (curses.KEY_DOWN, ord("j")):
            cursor = (cursor + 1) % (len(GROUPS) + 1)
        elif key == ord(" ") and cursor < len(GROUPS):
            group = GROUPS[cursor]
            if group in selected:
                selected.remove(group)
            else:
                selected.add(group)
        elif key in (10, 13, curses.KEY_ENTER) and cursor == len(GROUPS):
            return ",".join(group for group in GROUPS if group in selected)


def project(mode, source, destination, groups):
    source, destination = Path(source), Path(destination)
    groups = set(groups.split(","))
    if destination.is_symlink() or (destination.exists() and not destination.is_dir()):
        raise ValueError(f"配布先が通常のディレクトリではありません: {destination}")
    if mode == "check" and not destination.is_dir():
        return 1

    excluded = []
    for skill in sorted((source / "nozimin/skills").iterdir()):
        entry = skill / "SKILL.md"
        if not entry.is_file():
            continue
        frontmatter = entry.read_text(encoding="utf-8").split("---", 2)[1]
        match = re.search(r'^name:\s*"?(standard|mattpocock|pstack):', frontmatter, re.MULTILINE)
        if not match:
            raise ValueError(f"スキルのグループを判定できません: {entry}")
        if match[1] not in groups:
            excluded.extend(("--exclude", f"/nozimin/skills/{skill.name}/"))
    if "pstack" not in groups:
        excluded.extend(("--exclude", "/nozimin/agents/"))

    command = ["rsync", "-a", "--checksum", "--delete", "--delete-excluded", "--delay-updates", *excluded]
    if mode == "check":
        command.extend(("--dry-run", "--itemize-changes", "--omit-dir-times", "--no-times"))
    else:
        destination.mkdir(parents=True, exist_ok=True)
    result = subprocess.run([*command, f"{source}/", f"{destination}/"],
                            check=True, stdout=subprocess.PIPE)
    return int(mode == "check" and bool(result.stdout))


def main():
    if sys.argv[1] == "choose":
        try:
            selection = curses.wrapper(menu, sys.argv[2])
        except KeyboardInterrupt:
            return 2
        if selection is None:
            return 2
        os.write(3, (selection + "\n").encode())
        return 0
    return project(*sys.argv[1:])


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, curses.error, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
