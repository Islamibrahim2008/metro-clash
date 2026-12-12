#!/usr/bin/env python3
"""
Last Stop - Project Scanner (compact edition)
Run from the Godot project root:   python last_stop_scan.py
Creates: last_stop_audit_YYYYMMDD_HHMMSS.zip  (target: a few MB)

Packs readable source (gd/tscn/tres/shaders/json/md/cfg), slims huge scenes
(long data lines trimmed), redacts secrets, and writes a full asset inventory
+ script/scene index. Binary assets are listed, never copied (their .import files ARE kept).
"""
from __future__ import annotations
import os, re, zipfile
from collections import defaultdict
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent
OUT = ROOT / f"last_stop_audit_{datetime.now():%Y%m%d_%H%M%S}.zip"

# ---- size knobs (raw text bytes, before zip compression; zip is ~4-6x smaller)
MAX_FILE = 300_000      # per file after slimming; bigger gets truncated
MAX_TOTAL = 8_000_000   # total text packed
MAX_LINE = 240          # lines longer than this (mesh/array data) are trimmed

TEXT_EXTS = {".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc", ".json", ".cfg",
             ".md", ".txt", ".csv", ".godot", ".py", ".cs", ".import"}
SKIP_DIRS = {".git", ".godot", ".import", "__pycache__", ".venv", "venv", "node_modules",
             ".idea", ".vscode", "Library", "Temp", "obj", "bin", "export", "builds",
             "build", ".mono", "addons"}   # addons: inventoried by name only
SKIP_EXTS = {".uid"}   # .import kept: tells which model/texture + import settings
# NOTE: "token" is NOT here on purpose (attack_token.gd is a normal game file).
SECRET_NAME = re.compile(r"(secret|credential|private_key|api_?key|access_token|auth_token|\.env)", re.I)
SECRET_EXT = (".pem", ".key", ".p12", ".pfx", ".keystore", ".jks")
SECRET_LINE = re.compile(
    r'(?i)(client_secret|secret|password|passwd|api_?key|private_key|encryption_key|auth_token)'
    r'(\s*(?::\s*\w+\s*)?[:=]\s*)(["\'])[^"\']{4,}\3')

PRIORITY = [  # lower = packed first when the budget is tight
    (lambda r: r.startswith("docs/"), 0), (lambda r: r == "project.godot", 0),
    (lambda r: r.endswith(".gd"), 1), (lambda r: r.endswith(".gdshader"), 1),
    (lambda r: r.endswith((".json", ".cfg", ".md", ".csv")), 2),
    (lambda r: r.endswith(".tres"), 3), (lambda r: r.endswith(".tscn"), 4),
]
def prio(rel: str) -> int:
    for f, p in PRIORITY:
        if f(rel): return p
    return 5

def sensitive_file(p: Path) -> bool:
    n = p.name.lower()
    return bool(SECRET_NAME.search(n)) or n.endswith(SECRET_EXT)

def slim(rel: str, text: str) -> tuple[str, list[str]]:
    notes = []
    if "\x00" in text[:4000]:
        return "", ["binary"]
    # redact secrets
    text, n = SECRET_LINE.subn(lambda m: f'{m.group(1)}{m.group(2)}{m.group(3)}<REDACTED>{m.group(3)}', text)
    if n: notes.append(f"redacted {n} secret(s)")
    # trim giant data lines (PackedVector3Array, mesh blobs, base64...)
    if rel.endswith((".tscn", ".tres", ".json", ".import")):
        out, cut = [], 0
        for ln in text.splitlines():
            if len(ln) > MAX_LINE:
                out.append(ln[:MAX_LINE // 2] + f" ...<{len(ln)-MAX_LINE//2} chars omitted>")
                cut += 1
            else:
                out.append(ln)
        if cut: notes.append(f"{cut} long data lines trimmed")
        text = "\n".join(out)
    if len(text) > MAX_FILE:
        text = text[:MAX_FILE] + f"\n# ...TRUNCATED at {MAX_FILE} chars\n"
        notes.append("truncated")
    return text, notes

def walk():
    for cur, dirs, files in os.walk(ROOT):
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
        for f in sorted(files):
            p = Path(cur) / f
            if p == OUT or p.name == Path(__file__).name or p.name.startswith("last_stop_audit_"):
                continue
            yield p

def human(n: int) -> str:
    for u in ("B", "KB", "MB", "GB"):
        if n < 1024 or u == "GB": return f"{n:.0f}{u}" if u == "B" else f"{n:.1f}{u}"
        n /= 1024

def main():
    entries = []                                  # (rel, size, ext, path)
    for p in walk():
        try: size = p.stat().st_size
        except OSError: continue
        entries.append((p.relative_to(ROOT).as_posix(), size, p.suffix.lower(), p))
    # addons: list top-level folders only
    addons = ROOT / "addons"
    addon_names = sorted(d.name for d in addons.iterdir() if d.is_dir()) if addons.is_dir() else []

    packed, status, total = [], {}, 0
    cands = [e for e in entries if e[2] in TEXT_EXTS and e[2] not in SKIP_EXTS]
    cands.sort(key=lambda e: (prio(e[0]), e[1]))  # small + important first
    for rel, size, ext, p in cands:
        if sensitive_file(p):
            status[rel] = "SKIPPED sensitive name"; continue
        try: txt = p.read_bytes().decode("utf-8-sig", errors="replace")
        except Exception as e:
            status[rel] = f"read error {type(e).__name__}"; continue
        txt, notes = slim(rel, txt)
        if not txt:
            status[rel] = "binary content"; continue
        b = len(txt.encode("utf-8"))
        if total + b > MAX_TOTAL:
            status[rel] = "NOT PACKED (budget full)"; continue
        total += b
        packed.append((rel, txt))
        status[rel] = "packed" + (f" ({'; '.join(notes)})" if notes else "")

    # ---- indexes
    gd_idx, scenes = [], []
    for rel, txt in packed:
        if rel.endswith(".gd"):
            ext = re.search(r"^extends\s+(\S+)", txt, re.M)
            cn = re.search(r"^class_name\s+(\w+)", txt, re.M)
            gd_idx.append(f"| `{rel}` | {cn.group(1) if cn else ''} | {ext.group(1) if ext else ''} | "
                          f"{txt.count(chr(10))+1} | {len(re.findall(r'^\s*func ', txt, re.M))} |")
        elif rel.endswith(".tscn"):
            nodes = len(re.findall(r"^\[node ", txt, re.M))
            scenes.append(f"| `{rel}` | {nodes} |")

    by_dir = defaultdict(lambda: [0, 0])
    for rel, size, ext, _ in entries:
        if ext in TEXT_EXTS and status.get(rel, "").startswith("packed"): continue
        d = str(Path(rel).parent); by_dir[d][0] += 1; by_dir[d][1] += size
    inv = ["# Non-packed files (assets etc.): path | size"]
    for rel, size, ext, _ in entries:
        if not status.get(rel, "").startswith("packed"):
            inv.append(f"{rel} | {size} | {status.get(rel, 'asset')}")

    proj = ""
    pf = ROOT / "project.godot"
    if pf.exists():
        keep, cur = [], ""
        for ln in pf.read_text("utf-8", "replace").splitlines():
            if ln.startswith("["): cur = ln.strip()
            if cur in ("[application]", "[autoload]", "[input]", "[rendering]", "[physics]",
                       "[layer_names]", "[display]", "[network]", "[editor_plugins]"):
                keep.append(ln)
        proj = "\n".join(keep)

    rep = [
        "# Last Stop - Project Audit", "",
        f"- Generated: {datetime.now().astimezone().isoformat(timespec='seconds')}",
        f"- Files discovered: {len(entries)} | packed as text: {len(packed)} | text bytes: {total:,}",
        f"- Addons (inventory only): {', '.join(addon_names) or 'none'}", "",
        "## project.godot (key sections)", "```ini", proj or "not found", "```", "",
        "## Scripts", "| file | class_name | extends | lines | funcs |", "|---|---|---|---:|---:|", *gd_idx, "",
        "## Scenes", "| file | nodes |", "|---|---:|", *scenes, "",
        "## Non-packed files by folder", "| folder | files | bytes |", "|---|---:|---:|",
        *[f"| `{d}` | {c} | {human(s)} |" for d, (c, s) in sorted(by_dir.items())], "",
        "## Packed-file notes (only files with changes/skips)",
        *[f"- `{r}`: {s}" for r, s in status.items() if s != "packed"], "",
    ]
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        z.writestr("AUDIT_REPORT.md", "\n".join(rep))
        z.writestr("ASSET_INVENTORY.txt", "\n".join(inv))
        for rel, txt in packed:
            z.writestr(f"project_files/{rel}", txt)
    print(f"\nCreated: {OUT}\nZip size: {human(OUT.stat().st_size)} | text packed: {human(total)} "
          f"| files packed: {len(packed)}/{len(entries)}")
    print("Check the zip for anything private before uploading.")

if __name__ == "__main__":
    main()
