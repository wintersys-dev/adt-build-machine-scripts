import pathlib
import re
import subprocess

HELP_BLOCK_RE = re.compile(
    r'(?:#[^\n]*\n)?'
    r'if \[ "\$\{1\}" = "-h" \] \|\| \[ "\$\{1\}" = "--help" \]\n'
    r'then\n'
    r'\s*(?:"\$\{GREP\}"|grep) \'\^#:\' "\$0" \| (?:"\$\{CUT\}"|cut) -c 4-\n'
    r'\s*exit 0\n'
    r'fi\n*',
    re.MULTILINE,
)

for repo in sorted(d for d in pathlib.Path(".").iterdir() if d.is_dir()):
    is_build = (repo / "helpers").is_dir()
    dat_file = "/home/buildhome.dat" if is_build else "/home/homedir.dat"
    home_var = "BUILD_HOME" if is_build else "HOME"
    env_rel = "helpers/services/Environment.sh" if is_build else "utilities/config/Environment.sh"

    source_line = f'[ -r "${{{home_var}}}/{env_rel}" ] && . "${{{home_var}}}/{env_rel}"'
    clean_help = (
        'if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]\n'
        'then\n'
        '        "${GREP:-grep}" \'^#:\' "$0" | "${CUT:-cut}" -c 4-\n'
        '        exit 0\n'
        'fi\n'
    )

    updated = 0
    for sh in sorted(repo.rglob("*.sh")):
        if sh.name == "Environment.sh":
            continue
        orig = sh.read_text(encoding="utf-8", errors="replace")

        # Fix any "${ECHO}" in the missing dat_file else branch before Environment.sh is sourced
        text = orig.replace(
            f'"${{ECHO}}" "Application root configuration file missing at {dat_file}" >&2',
            f'echo "Application root configuration file missing at {dat_file}" >&2',
        )

        # Move -h|--help block immediately after the Environment.sh source line
        if source_line in text and HELP_BLOCK_RE.search(text):
            text = HELP_BLOCK_RE.sub("", text, count=1)
            text = text.replace(source_line, f"{source_line}\n\n{clean_help}", 1)

        if text != orig:
            sh.write_text(text, encoding="utf-8")
            if subprocess.run(["/bin/sh", "-n", str(sh)], capture_output=True).returncode != 0:
                sh.write_text(orig, encoding="utf-8")
                print(f"REVERTED: {sh}")
            else:
                updated += 1

    print(f"{repo.name}: updated {updated} scripts")
