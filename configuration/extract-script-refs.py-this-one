#!/usr/bin/env python3
"""
Wintersys ADT POSIX Script Reference Extractor
Recursively scans .sh scripts for external .sh script invocations,
defines a variable at the top of the file for each referenced script,
and replaces inline full-path calls with "${var_name}".
"""

import argparse
import re
import sys
from pathlib import Path

# Matches any .sh path (rooted at ${VAR}, $VAR, /, ./, ../, or relative subdir/script.sh)
SCRIPT_CALL_RE = re.compile(
    r"""(?P<quote>["']?)"""
    r"""(?P<path>(?:\$\{?[A-Za-z_][A-Za-z0-9_]*\}?|\.\.?|/)?[A-Za-z0-9_./${}-]+/[A-Za-z0-9_-]+\.sh)"""
    r"""(?P=quote)"""
)


def camel_to_snake(name: str) -> str:
    """Convert ManageTaskLock -> manage_task_lock."""
    s1 = re.sub(r"([A-Z]+)([A-Z][a-z])", r"\1_\2", name)
    s2 = re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", s1)
    return re.sub(r"[^a-z0-9]+", "_", s2.lower()).strip("_")


def make_var_name(script_path: str, used_names: set[str]) -> str:
    stem = Path(script_path).stem
    base = f"{camel_to_snake(stem)}_script"
    candidate = base
    counter = 2
    while candidate in used_names:
        candidate = f"{base}_{counter}"
        counter += 1
    used_names.add(candidate)
    return candidate


def strip_comment(line: str) -> str:
    in_single = False
    in_double = False
    escaped = False
    for i, ch in enumerate(line):
        if escaped:
            escaped = False
            continue
        if ch == "\\" and not in_single:
            escaped = True
            continue
        if ch == "'" and not in_double:
            in_single = not in_single
        elif ch == '"' and not in_single:
            in_double = not in_double
        elif ch == "#" and not in_single and not in_double:
            if i == 0 or line[i - 1].isspace():
                return line[:i]
    return line


def process_script(text: str, min_occurrences: int = 2) -> tuple[str, dict[str, str]]:
    lines = text.splitlines()

    # Track already-defined *_script="..." assignments so we reuse them instead of duplicating
    existing_defs: dict[str, str] = {}
    used_names: set[str] = set()
    assign_re = re.compile(r'^\s*([a-z_][a-z0-9_]*)=["\']?([^"\']+\.sh)["\']?\s*$')

    for line in lines:
        code = strip_comment(line)
        m = assign_re.match(code)
        if m:
            var_name, target_path = m.group(1), m.group(2)
            existing_defs[target_path] = var_name
            used_names.add(var_name)

    # Count occurrences of external script paths across non-assignment, non-comment code
    counts: dict[str, int] = {}
    for line in lines:
        code = strip_comment(line)
        if assign_re.match(code):
            continue
        for m in SCRIPT_CALL_RE.finditer(code):
            path_str = m.group("path")
            counts[path_str] = counts.get(path_str, 0) + 1

    # Decide which paths to extract
    path_to_var: dict[str, str] = {}
    new_declarations: list[str] = []

    for path_str, count in counts.items():
        if path_str in existing_defs:
            path_to_var[path_str] = existing_defs[path_str]
        elif count >= min_occurrences:
            var_name = make_var_name(path_str, used_names)
            path_to_var[path_str] = var_name
            new_declarations.append(f'{var_name}="{path_str}"')

    if not path_to_var:
        return text, {}

    # Replace inline references outside comments and assignment definitions
    updated_lines: list[str] = []
    for line in lines:
        code = strip_comment(line)
        comment = line[len(code):]

        if assign_re.match(code):
            updated_lines.append(line)
            continue

        def replacer(match: re.Match) -> str:
            p = match.group("path")
            if p in path_to_var:
                return f'"${{{path_to_var[p]}}}"'
            return match.group(0)

        new_code = SCRIPT_CALL_RE.sub(replacer, code)
        updated_lines.append(f"{new_code}{comment}")

    # Insert new variable declarations right after shebang + top header comments
    if new_declarations:
        insert_idx = 0
        if updated_lines and updated_lines[0].startswith("#!"):
            insert_idx = 1
        while insert_idx < len(updated_lines) and (
            updated_lines[insert_idx].strip().startswith("#")
            or updated_lines[insert_idx].strip() == ""
        ):
            insert_idx += 1

        block = new_declarations + [""]
        updated_lines = updated_lines[:insert_idx] + block + updated_lines[insert_idx:]

    result = "\n".join(updated_lines) + ("\n" if text.endswith("\n") else "")
    return result, path_to_var


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Hoist external .sh script paths into top-level variables."
    )
    parser.add_argument(
        "directory",
        help="Root directory to scan recursively for .sh scripts",
    )
    parser.add_argument(
        "-i",
        "--in-place",
        action="store_true",
        help="Modify .sh files in place (default is dry-run preview)",
    )
    parser.add_argument(
        "-m",
        "--min-count",
        type=int,
        default=2,
        help="Minimum calls in a file before extracting to a variable (default: 2; use 1 for all)",
    )
    args = parser.parse_args()

    root = Path(args.directory)
    if not root.is_dir():
        print(f"Error: {root} is not a directory", file=sys.stderr)
        sys.exit(1)

    for sh_file in sorted(root.rglob("*.sh")):
        if not sh_file.is_file():
            continue
        original = sh_file.read_text(encoding="utf-8")
        updated, extracted = process_script(original, min_occurrences=args.min_count)

        if extracted and updated != original:
            if args.in_place:
                sh_file.write_text(updated, encoding="utf-8")
                print(f"Updated {sh_file} ({len(extracted)} script refs)")
            else:
                print(f"=== {sh_file} ===")
                for p, var in extracted.items():
                    print(f'  {var}="{p}"')


if __name__ == "__main__":
    main()
