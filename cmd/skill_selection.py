import curses
import os
from pathlib import Path
import re
import subprocess
import sys


GROUPS = ("standard", "mattpocock", "pstack")


def menu(screen):
    selected = set(GROUPS)
    cursor = 0
    screen.keypad(True)
    while True:
        screen.erase()
        rows = [
            "インストールするスキルを選択してください",
            "↑↓ 移動 / Space 選択 / Enter 決定 / q キャンセル",
            "",
            *(f"[{'x' if group in selected else ' '}] nozimin:{group}:*" for group in GROUPS),
            "submit",
        ]
        height, width = screen.getmaxyx()
        for index, row in enumerate(rows[: max(0, height - 1)]):
            screen.addnstr(index, 0, row, max(0, width // 2 - 1),
                           curses.A_REVERSE if index == cursor + 3 else curses.A_NORMAL)
        screen.refresh()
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
            selection = curses.wrapper(menu)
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
