#!/usr/bin/env python3
"""Builds the self-contained scripts of this repository.

Copies the texts of locale/*.ini (and, if SHARED_FILE is set, common code) into each
script of SCRIPTS, between its BEGIN/END marks, and checks the texts. The same file
serves sequence-scripts-for-obs and direct-to-program-for-obs: only the settings below change.

    python3 tools/sync.py           updates the scripts
    python3 tools/sync.py --check   changes nothing; fails if a script is out of
                                    date or something is wrong (used by the CI)

Errors stop the build. Warnings are printed and do not.
"""
import pathlib
import re
import sys

# ---- settings of this repository
SCRIPTS = ["sequence-to-scenes.lua", "sequence-to-sources.lua"]
SHARED_FILE = "common/shared.lua"   # code copied into every script (None: no such file)
# ----

ROOT = pathlib.Path(__file__).resolve().parent.parent
BASE_LOCALE = "en-US"               # fills in what the other languages lack
# Every locale/<name>.ini is a language (same names as the OBS ones: es-ES, de-DE...)
LOCALES = [BASE_LOCALE] + sorted(
    p.stem for p in (ROOT / "locale").glob("*.ini") if p.stem != BASE_LOCALE)
SHARED = "shared"                   # section of the .ini that goes into every script
MAX_LINE = 100
LOCALE_MARK = "locale/*.ini"

errors, warnings = [], []


def error(msg):
    errors.append(msg)


def warn(msg):
    warnings.append(msg)


# --------------------------------------------------------------------------
# Reading locale/*.ini
# --------------------------------------------------------------------------

LINE_RE = re.compile(r'^([A-Za-z0-9_]+)\s*=\s*"(.*)"\s*$')
UNESCAPED_QUOTE = re.compile(r'(?<!\\)(?:\\\\)*"')
FORMAT_RE = re.compile(r"%[-+ #0]*\d*(?:\.\d+)?[a-zA-Z%]")


def read_ini(path):
    """{section: {key: text}}, keeping the order of the file. The text keeps its
    escapes (\\" \\n \\\\), which are the same as in a Lua string."""
    sections, current = {}, None
    for n, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = raw.strip()
        where = f"{path.relative_to(ROOT)}:{n}"
        if not line or line[0] in ";#":
            continue
        m = re.match(r"^\[([A-Za-z0-9_.-]+)\]$", line)
        if m:
            current = sections.setdefault(m.group(1), {})
            continue
        m = LINE_RE.match(line)
        if not m:
            error(f'{where}: expected key="text"')
            continue
        if current is None:
            error(f"{where}: text outside a [section]")
            continue
        key, text = m.groups()
        if UNESCAPED_QUOTE.search(text.replace('\\"', "")):
            error(f'{where}: quote inside the text must be written \\"')
        if key in current:
            error(f"{where}: repeated key '{key}'")
        current[key] = text
    return sections


def check_locales(ini):
    """Compares each locale with the first one"""
    base_name = LOCALES[0]
    base = ini[base_name]
    for name in LOCALES[1:]:
        other = ini[name]
        for section in base:
            if section not in other:
                warn(f"{name}.ini lacks [{section}] ({base_name} is shown)")
                continue
            for key, text in base[section].items():
                if key not in other[section]:
                    warn(f"{name}.ini [{section}] lacks '{key}' ({base_name} is shown)")
                elif FORMAT_RE.findall(text) != FORMAT_RE.findall(other[section][key]):
                    error(f"{name}.ini [{section}] '{key}': the %s, %d... differ "
                          f"from {base_name}")
        for section, keys in other.items():
            for key in keys:
                if key not in base.get(section, {}):
                    error(f"{name}.ini [{section}] '{key}' does not exist in {base_name}")
    for section in base:
        if section != SHARED and section + ".lua" not in SCRIPTS:
            error(f"{base_name}.ini: [{section}] matches no script")
    for script in SCRIPTS:
        section = script[:-4]
        for key in base.get(section, {}):
            if key in base.get(SHARED, {}):
                error(f"{base_name}.ini: '{key}' is in [{SHARED}] and in [{section}]")
    # The same text in every script's section could go into [shared]
    sections = [s[:-4] for s in SCRIPTS]
    if len(sections) < 2:
        return
    for key in base.get(sections[0], {}):
        if all(len({ini[n].get(s, {}).get(key) for s in sections} - {None}) == 1
               and all(key in ini[n].get(s, {}) for s in sections) for n in LOCALES):
            warn(f"'{key}' has the same text in all scripts: it could go into [{SHARED}]")


# --------------------------------------------------------------------------
# Generating the texts block
# --------------------------------------------------------------------------

def lua_string(prefix, text, last_suffix):
    """Lines of `prefix "text"`, broken at spaces into `.. "..."` so that each line
    fits in MAX_LINE (a single word longer than that stays whole)."""
    tokens = re.findall(r"^\s+|\S+\s*", text) or [""]
    lines, current, lead = [], "", prefix
    for token in tokens:
        if current and len(lead) + len(current) + len(token) + 2 + len(last_suffix) > MAX_LINE:
            lines.append(f'{lead}"{current}"')
            current, lead = "", " " * 8 + ".. "
        current += token
    lines.append(f'{lead}"{current}"{last_suffix}')
    return lines


def texts_block(ini, script):
    section = script[:-4]
    out = [
        "-- Texts of the interface and of the log, per language (from locale/*.ini). The",
        "-- first locale fills in what another lacks; MSG holds the ones of the chosen",
        "-- language (see set_language).",
        "local LOCALES = { " + ", ".join(f'"{n}"' for n in LOCALES) + " }",
        "local TEXTS = {}",
    ]
    for name in LOCALES:
        out.append(f'TEXTS["{name}"] = {{')
        for part in (SHARED, section):
            for key, text in ini[name].get(part, {}).items():
                out += lua_string(f"    {key} = ", text, ",")
        out.append("}")
    out.append("local MSG = {}")
    return "\n".join(out) + "\n"


# --------------------------------------------------------------------------
# Putting the blocks into the scripts
# --------------------------------------------------------------------------

def put(script_text, script, mark, content):
    pattern = re.compile(
        r"(^-- >>> BEGIN " + re.escape(mark) + r"[^\n]*\n)(.*?)(^-- <<< END " + re.escape(mark) + r"\n)",
        re.MULTILINE | re.DOTALL)
    found = pattern.findall(script_text)
    if len(found) != 1:
        error(f"{script}: needs exactly one pair of BEGIN/END {mark} marks "
              f"(found {len(found)})")
        return script_text
    return pattern.sub(lambda m: m.group(1) + content + m.group(3), script_text)


USED_RE = [
    re.compile(r"\bMSG\.([a-z_]+)"),
    re.compile(r'\blabel\(\s*[^,()]+,\s*"([a-z_]+)"\s*\)'),
    re.compile(r'\btext\s*=\s*"([a-z_]+)"'),
    re.compile(r"\bTEXTS\[[^\]]+\]\.([a-z_]+)"),
]


def used_keys(lua):
    code = "\n".join(line.split("--", 1)[0] for line in lua.splitlines())  # no comments
    return {k for r in USED_RE for k in r.findall(code)}


def main():
    check_only = "--check" in sys.argv[1:]
    ini = {}
    for name in LOCALES:
        path = ROOT / "locale" / f"{name}.ini"
        if not path.exists():
            error(f"missing {path.relative_to(ROOT)}")
            continue
        ini[name] = read_ini(path)
    shared = ""
    if SHARED_FILE:
        shared_path = ROOT / SHARED_FILE
        shared = shared_path.read_text(encoding="utf-8") if shared_path.exists() else ""
        if not shared:
            error(f"missing {SHARED_FILE}")
        # Its "---@diagnostic" line (and the comment above it) only makes sense in the
        # file itself: in a script it would hide the analyzer's warnings
        shared = re.sub(r"^-- Alone, this file.*\n---@diagnostic .*\n", "", shared,
                        flags=re.MULTILINE)
    if errors:
        return finish(False)
    check_locales(ini)

    results, shared_used = {}, set()
    for script in SCRIPTS:
        path = ROOT / script
        before = path.read_text(encoding="utf-8")
        after = put(before, script, LOCALE_MARK, texts_block(ini, script))
        if SHARED_FILE:
            after = put(after, script, SHARED_FILE, shared)
        results[script] = (before, after)

        used = used_keys(after)
        own = set(ini[LOCALES[0]].get(script[:-4], {}))
        common = set(ini[LOCALES[0]].get(SHARED, {}))
        for key in sorted(used - own - common):
            error(f"{script}: uses MSG.{key}, which is not in {LOCALES[0]}.ini")
        for key in sorted(own - used):
            warn(f"{script}: '{key}' of [{script[:-4]}] is not used")
        shared_used |= used
        for n, line in enumerate(after.splitlines(), 1):
            if len(line) > MAX_LINE:
                warn(f"{script}:{n}: line with {len(line)} characters (max. {MAX_LINE})")
    for key in sorted(set(ini[LOCALES[0]].get(SHARED, {})) - shared_used):
        warn(f"'{key}' of [{SHARED}] is not used by any script")

    if errors:
        return finish(False)
    stale = [s for s, (b, a) in results.items() if b != a]
    if check_only:
        for s in stale:
            error(f"{s} is out of date: run python3 tools/sync.py")
        return finish(not stale, "up to date" if not stale else "")
    for s in stale:
        (ROOT / s).write_text(results[s][1], encoding="utf-8")
    return finish(True, "updated: " + ", ".join(stale) if stale else "nothing to update")


def finish(ok, summary=""):
    for w in warnings:
        print("warning:", w)
    for e in errors:
        print("error:", e)
    if summary:
        print(summary)
    return 0 if ok and not errors else 1


if __name__ == "__main__":
    sys.exit(main())
