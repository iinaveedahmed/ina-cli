#!/usr/bin/env python3
"""Generate docs/FUNCTIONS.md and docs/ALIAS.md from the fish sources and the man page.

    scripts/gen-docs.py           rewrite both files
    scripts/gen-docs.py --check   exit 1 if either is out of date (used by the tests)

Sources of truth:
  - which functions/aliases exist, and what aliases run: configs/
  - one-line function descriptions: each function's --description
  - categories, usage and alias descriptions: man/ina-cli.1
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIGS = ROOT / "configs"
MAN = ROOT / "man" / "ina-cli.1"

# Kept in step with IGNORE in tests/coverage.fish: internal, not user-facing.
def coverage_ignore():
    text = (ROOT / "tests" / "coverage.fish").read_text()
    m = re.search(r"set -l IGNORE \\\n(.*?)\n\s*\n", text, re.S)
    names = set()
    if m:
        for line in m.group(1).splitlines():
            names.update(w for w in line.replace("\\", " ").split() if not w.startswith("#"))
    return names


def clean_groff(s):
    s = re.sub(r"\\f[BIRP]", "", s)
    s = s.replace("\\-", "-").replace("\\(em", "—").replace("\\&", "").replace("\\(ua", "↑")
    s = s.replace("\\(da", "↓").replace("\\e", "\\")
    s = re.sub(r'^\.(B|I|BR|IR|RB|RI)\s+', "", s)
    s = s.replace('"', "") if s.count('"') % 2 == 0 and s.startswith('"') else s
    return s.strip()


def man_sections(title):
    """{name: (category, usage, description)} for one .SH section of the man page."""
    lines = MAN.read_text().splitlines()
    out, inside, cat = {}, False, ""
    for i, line in enumerate(lines):
        if line.startswith(".SH "):
            inside = line[4:].strip().strip('"') == title
            continue
        if not inside:
            continue
        if line.startswith(".SS "):
            cat = clean_groff(line[4:].strip('"'))
            continue
        if line == ".TP" and i + 1 < len(lines) and lines[i + 1].startswith(".B "):
            head = clean_groff(lines[i + 1][3:])
            usage, desc = "", ""
            j = i + 2
            if j < len(lines) and not lines[j].startswith("."):
                nxt = clean_groff(lines[j])
                # Function entries put usage on this line; alias entries their description.
                usage, desc = nxt, nxt
                j += 1
            while j < len(lines) and lines[j].startswith(".") and lines[j] not in (".TP",) and not lines[j].startswith(".SS"):
                if lines[j] == ".RS":
                    j += 1
                    break
                j += 1
            if j < len(lines) and not lines[j].startswith("."):
                desc_rs = clean_groff(lines[j])
            else:
                desc_rs = ""
            # "podmon [--once] ..." / "weather [city]": usage on the heading line.
            first, _, extra = head.partition(" ")
            if extra and not re.match(r"^[/,]", extra.strip()) and not first.endswith(","):
                usage = (extra.strip() + " " + usage).strip() if usage and usage != desc else extra.strip()
                names = [first]
            else:
                names = [n.split()[0] for n in re.split(r"\s*[,/]\s*", head) if n.split()]
            for name in names:
                if name not in out:
                    out[name] = (cat, usage, desc, desc_rs)
    return out


def fish_files():
    for d in ("conf.d", "functions"):
        yield from sorted((CONFIGS / d).glob("*.fish"))


FUNC_RE = re.compile(r"^\s*function\s+(\S+)(.*)$")
DESC_RE = re.compile(r"""(?:--description|-d)\s+(?:'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)")""")


def functions():
    found = {}
    for f in fish_files():
        for line in f.read_text().splitlines():
            m = FUNC_RE.match(line)
            if not m:
                continue
            name, rest = m.group(1), m.group(2)
            d = DESC_RE.search(rest)
            desc = (d.group(1) or d.group(2) or "").replace("\\'", "'") if d else ""
            found.setdefault(name, desc)
    return found


ALIAS_RE = re.compile(r"""^\s*alias\s+([^=\s]+)\s*=\s*(?:'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)"|(\S+))""")
NEEDS_RE = re.compile(r"(?:command\s+-v|type\s+-q|command\s+-q)\s+([\w.+-]+)")
OPENERS = re.compile(r"^\s*(if|function|for|while|switch|begin)\b")


def needs_of(conditions):
    """Tools an alias needs, from its enclosing `if` lines. `not command -v X`
    is a fallback condition, not a need; `a; or b` means either will do."""
    parts = []
    for c in conditions:
        pos = [n for n in NEEDS_RE.findall(c) if not re.search(r"\bnot\s+(?:command\s+-[vq]|type\s+-q)\s+" + re.escape(n) + r"\b", c)]
        if not pos:
            continue
        parts.append(" or ".join(pos) if re.search(r"(;|\bor\b)\s*or\b|\|\|", c) or "; or " in c else ", ".join(pos))
    return [p for p in dict.fromkeys(parts)]


def aliases():
    found = {}
    for f in sorted((CONFIGS / "conf.d").glob("*.fish")):
        stack = []  # condition text of each open block ('' for non-if blocks)
        for line in f.read_text().splitlines():
            code = line.split("#", 1)[0] if not line.lstrip().startswith("alias") else line
            m = ALIAS_RE.match(line)
            if m:
                name = m.group(1)
                value = next(g for g in m.groups()[1:] if g is not None)
                needs = needs_of(stack)
                if name not in found:
                    found[name] = (value, needs)
                continue
            o = OPENERS.match(code)
            if o:
                stack.append(code if o.group(1) == "if" else "")
            elif re.match(r"^\s*end\b", code) and stack:
                stack.pop()
            elif re.match(r"^\s*else\s+if\b", code) and stack:
                stack[-1] = code
    return found


def md_cell(s):
    return s.replace("|", "\\|").replace("\n", " ")


def code(s):
    s = md_cell(s)
    return f"`{s}`" if "`" not in s else f"``{s}``"


HEADER = """<!-- Generated by scripts/gen-docs.py from configs/ and man/ina-cli.1. Don't edit by hand: run scripts/gen-docs.py -->
"""


def render_functions():
    ignore = coverage_ignore()
    funcs = {n: d for n, d in functions().items() if not n.startswith("_") and n not in ignore and not n.startswith("fish_")}
    man = man_sections("FISH SHELL FUNCTIONS")
    man_alias = man_sections("FISH SHELL ALIASES")
    groups = {}
    for name in sorted(funcs):
        cat, usage, _, _ = man.get(name) or man_alias.get(name) or ("Other", "", "", "")
        cat = cat.replace(" Functions", "").replace("Assistant", "assistant") or "Other"
        groups.setdefault(cat, []).append((name, usage, funcs[name]))
    order = [clean_groff(c).replace(" Functions", "").replace("Assistant", "assistant") for c in dict.fromkeys(v[0] for v in man.values())]
    out = [HEADER, "# Functions\n",
           f"All {sum(len(v) for v in groups.values())} ina-cli fish functions. Every one has `--help` or a man-page entry with "
           "examples: `man ina-cli` (F1 in kitty). See also [ALIAS.md](ALIAS.md).\n"]
    cats = [c for c in order if c in groups] + sorted(c for c in groups if c not in order)
    out.append("**Sections:** " + " · ".join(f"[{c}](#{anchor(c)})" for c in cats) + "\n")
    for cat in cats:
        out.append(f"## {cat}\n")
        out.append("| Function | Usage | What it does |")
        out.append("|---|---|---|")
        for name, usage, desc in groups[cat]:
            u = code(f"{name} {usage}".strip()) if usage and not usage.startswith(name) else code(usage or name)
            out.append(f"| **{name}** | {u} | {md_cell(desc)} |")
        out.append("")
    return "\n".join(out)


def anchor(title):
    a = title.lower()
    a = re.sub(r"[^\w\- ]", "", a)
    return a.replace(" ", "-")


def render_aliases():
    als = aliases()
    man = man_sections("FISH SHELL ALIASES")
    groups = {}
    for name in sorted(als):
        cat, _, desc, _ = man.get(name, ("Other", "", "", ""))
        groups.setdefault(cat or "Other", []).append((name, als[name][0], als[name][1], desc))
    order = list(dict.fromkeys(v[0] for v in man.values()))
    cats = [c for c in order if c in groups] + sorted(c for c in groups if c not in order)
    out = [HEADER, "# Aliases\n",
           f"All {len(als)} ina-cli aliases. Aliases that need a tool exist only when that tool is installed, and "
           "apply to interactive fish only (never scripts). Reach the original command with `command <name>`, "
           "e.g. `command grep`. See also [FUNCTIONS.md](FUNCTIONS.md).\n"]
    out.append("**Sections:** " + " · ".join(f"[{c}](#{anchor(c)})" for c in cats) + "\n")
    for cat in cats:
        out.append(f"## {cat}\n")
        out.append("| Alias | Runs | Needs | What it does |")
        out.append("|---|---|---|---|")
        for name, value, needs, desc in groups[cat]:
            out.append(f"| **{md_cell(name)}** | {code(value)} | {', '.join(needs) or '—'} | {md_cell(desc)} |")
        out.append("")
    return "\n".join(out)


def main():
    targets = {ROOT / "docs" / "FUNCTIONS.md": render_functions(), ROOT / "docs" / "ALIAS.md": render_aliases()}
    if "--check" in sys.argv:
        stale = [p.name for p, text in targets.items() if not p.exists() or p.read_text() != text]
        if stale:
            print("out of date: " + ", ".join(stale) + " (run scripts/gen-docs.py)")
            return 1
        return 0
    for p, text in targets.items():
        p.write_text(text)
        print(f"wrote {p.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
