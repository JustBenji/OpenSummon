#!/usr/bin/env python3
"""Static fairness, ToS-safety, Lua 5.1 syntax, TOC, and size audit for OpenSummon."""

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
ADDON = ROOT / "OpenSummon"
TOC = ADDON / "OpenSummon.toc"
MAX_BYTES = 250 * 1024

BANNED_NAMES = [
    "doc porter",
    "bloodthirsty demon",
    "jmy kargath",
]

BANNED_PATTERNS = [
    (re.compile(r"\bIsVig\b"), "banned VIP function IsVig"),
    (re.compile(r"\bIsCreator\b"), "banned creator function IsCreator"),
    (re.compile(r"\bVigStanding\b"), "banned routing function VigStanding"),
    (re.compile(r"\bPickBefore\b"), "banned routing function PickBefore"),
    (re.compile(r"\bProofCheck\b"), "banned proof function ProofCheck"),
    (re.compile(r"\bvigProofs\b"), "banned identifier vigProofs"),
    (re.compile(r"\bAcceptTrade\b"), "ToS-unsafe API AcceptTrade"),
    (re.compile(r"\bSetTradeMoney\b"), "ToS-unsafe API SetTradeMoney"),
]


def strip_lua_comments_and_strings(src: str) -> str:
    """Remove Lua comments and quoted strings so syntax checks don't hit prose."""
    out = []
    i = 0
    n = len(src)
    while i < n:
        ch = src[i]
        # Long comment --[[ ... ]]
        if src.startswith("--[[", i):
            end = src.find("]]", i + 4)
            i = n if end == -1 else end + 2
            out.append(" ")
        # Line comment --
        elif src.startswith("--", i):
            end = src.find("\n", i + 2)
            i = n if end == -1 else end
            out.append(" ")
        # Long string [[ ... ]]
        elif src.startswith("[[", i):
            end = src.find("]]", i + 2)
            i = n if end == -1 else end + 2
            out.append('""')
        # Single/double quoted string
        elif ch in ('"', "'"):
            quote = ch
            i += 1
            while i < n:
                if src[i] == "\\" and i + 1 < n:
                    i += 2
                    continue
                if src[i] == quote:
                    i += 1
                    break
                i += 1
            out.append('""')
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def check_lua_51(path: Path, src: str) -> list[str]:
    errs = []
    code = strip_lua_comments_and_strings(src)

    # Disallowed Lua 5.2+/5.3+ constructs.
    if re.search(r"\bgoto\b", code):
        errs.append(f"{path.name}: Lua 5.2+ 'goto' keyword found")
    if re.search(r"::[A-Za-z_]\w*::", code):
        errs.append(f"{path.name}: Lua 5.2+ label '::name::' found")
    if "//" in code:
        errs.append(f"{path.name}: Lua 5.3+ floor division '//' found")

    # Balanced delimiters.
    pairs = {"(": ")", "{": "}", "[": "]"}
    closing = {")": "(", "}": "{", "]": "["}
    stack = []
    for ch in code:
        if ch in pairs:
            stack.append(ch)
        elif ch in closing:
            if not stack or stack[-1] != closing[ch]:
                errs.append(f"{path.name}: unbalanced delimiter '{ch}'")
                break
            stack.pop()
    if stack:
        errs.append(f"{path.name}: unclosed delimiter '{stack[-1]}'")

    # Balanced Lua block keywords (note: elseif does not open a new end).
    tokens = re.findall(r"\b(?:function|if|for|while|repeat|do|end|until|then|else|elseif)\b", code)
    # Count openers vs closers: 'for'/'while' always pair with a 'do', so ignore 'do' inside 'for'/'while'.
    block_depth = 0
    repeat_depth = 0
    expect_do = False
    for tok in tokens:
        if tok in ("for", "while"):
            expect_do = True
            block_depth += 1
        elif tok == "do":
            if expect_do:
                expect_do = False
            else:
                block_depth += 1
        elif tok in ("function", "if"):
            block_depth += 1
        elif tok == "repeat":
            repeat_depth += 1
        elif tok == "end":
            block_depth -= 1
            if block_depth < 0:
                errs.append(f"{path.name}: extra 'end' keyword")
                break
        elif tok == "until":
            repeat_depth -= 1
            if repeat_depth < 0:
                errs.append(f"{path.name}: extra 'until' keyword")
                break
    if block_depth != 0:
        errs.append(f"{path.name}: unbalanced block depth ({block_depth})")
    if repeat_depth != 0:
        errs.append(f"{path.name}: unbalanced repeat/until depth ({repeat_depth})")

    return errs


def main() -> int:
    errors: list[str] = []

    if not TOC.exists():
        print(f"FAIL: missing TOC {TOC}")
        return 1

    toc_lines = [
        line.strip()
        for line in TOC.read_text(encoding="utf-8").splitlines()
        if line.strip() and not line.strip().startswith("#")
    ]
    if not toc_lines:
        errors.append("OpenSummon.toc lists no Lua files")

    for rel in toc_lines:
        target = ADDON / rel.replace("\\", "/")
        if not target.exists():
            errors.append(f"TOC file missing on disk: {rel}")

    lua_files = sorted(ADDON.rglob("*.lua"))
    total_bytes = TOC.stat().st_size
    for lf in lua_files:
        raw = lf.read_text(encoding="utf-8")
        total_bytes += lf.stat().st_size
        lower = raw.lower()
        for banned in BANNED_NAMES:
            if banned in lower:
                errors.append(f"{lf.relative_to(ROOT)}: contains banned hardcoded name '{banned}'")
        for pat, desc in BANNED_PATTERNS:
            if pat.search(raw):
                errors.append(f"{lf.relative_to(ROOT)}: contains {desc}")
        errors.extend(check_lua_51(lf, raw))

    if total_bytes >= MAX_BYTES:
        errors.append(f"Total addon size {total_bytes} bytes exceeds limit {MAX_BYTES} bytes")

    if errors:
        print("FAIRNESS AUDIT FAILED:")
        for e in errors:
            print(f"  - {e}")
        return 1

    print(
        f"FAIRNESS AUDIT PASSED: {len(lua_files)} Lua files, "
        f"{len(toc_lines)} TOC entries, {total_bytes} bytes ({total_bytes / 1024:.1f} KB), "
        f"0 banned names, 0 VIP functions, 0 unsafe trade APIs."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
