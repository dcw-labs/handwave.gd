#!/usr/bin/env python3
"""handwave.gd's playtest todo list (checklist.json), the agent's side. Python 3 standard library only.

An agent writes ordered steps or recent changes to verify in the current playtest run. The running game polls
checklist.json (every 0.5 s), shows the steps in the overlay (both Compact Playtest and Tools, plus an optional
click-through corner card while collapsed), and writes pass/fail/skip decisions and linked fail-pin ids back under
<file>.lock. Every write goes through patch.py's file protocol: .tmp + rename under <file>.lock, rev up by one.

handwave.py (`todo`) and mcp/server.py (`handwave_get_checklist`, `handwave_set_checklist`) are thin layers here.
"""
import os
import re
import time

import patch

FILE = "checklist.json"
STATUSES = ("pending", "passed", "failed", "skipped")  # handwave_checklist.gd (STATUSES) is the same: change both
ID_RE = re.compile(r"[\w.-]+")


def checklist_path(folder):
    return os.path.join(folder, FILE)


def _utc():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def _normalize_item(raw, default_id, by, stamp):
    if isinstance(raw, str):
        text = raw.strip()
        if not text:
            raise ValueError("a checklist item's text cannot be empty")
        return {"id": default_id, "text": text, "status": "pending", "by": by, "time": stamp}
    if not isinstance(raw, dict):
        raise ValueError("each checklist item must be a string or an object with `text`")
    text = str(raw.get("text") or "").strip()
    if not text:
        raise ValueError("each checklist item needs a non-empty `text`")
    ident = str(raw.get("id") or default_id).strip()
    if not ID_RE.fullmatch(ident):
        raise ValueError(f"a checklist item's id is letters, digits, '_', '.' and '-', got {ident!r}")
    status = str(raw.get("status") or "pending").strip()
    if status not in STATUSES:
        raise ValueError(f"status must be one of {', '.join(STATUSES)}; got {status!r}")
    item = {"id": ident, "text": text, "status": status, "by": str(raw.get("by") or by), "time": str(raw.get("time") or stamp)}
    for field in ("scene", "target", "note"):
        val = raw.get(field)
        if val is not None and str(val).strip() != "":
            item[field] = str(val).strip()
    for field in ("pin", "fail_pin"):
        val = raw.get(field)
        if val is not None:
            if isinstance(val, bool) or not isinstance(val, int):
                raise ValueError(f"`{field}` must be an integer pin id, got {val!r}")
            item[field] = int(val)
    if raw.get("checked"):
        item["checked"] = str(raw["checked"])
    return item


def _next_num(items):
    return max([int(m.group(1)) for m in (re.fullmatch(r"t(\d+)", str(it.get("id", ""))) for it in items if isinstance(it, dict)) if m] or [0])


def load_checklist(folder):
    """Read-only: returns {version, rev, title, by, written, items} (empty items when the file is absent)."""
    doc = patch.read(checklist_path(folder), {"version": 1, "rev": 0, "title": "", "items": []})
    if not isinstance(doc, dict):
        doc = {"version": 1, "rev": 0, "title": "", "items": []}
    if not isinstance(doc.get("items"), list):
        doc["items"] = []
    doc.setdefault("version", 1)
    doc.setdefault("rev", 0)
    doc.setdefault("title", "")
    return doc


def counts(doc):
    items = [it for it in (doc.get("items") or []) if isinstance(it, dict)]
    out = {"total": len(items), "pending": 0, "passed": 0, "failed": 0, "skipped": 0}
    for it in items:
        st = str(it.get("status", "pending"))
        if st in out:
            out[st] += 1
        else:
            out["pending"] += 1
    out["done"] = out["passed"] + out["failed"] + out["skipped"]
    return out


def set_checklist(folder, items, title=None, by="agent", append=False):
    """Replace (or append to) checklist.json under its lock. `items` is a list of strings or item dicts.
    Returns the written document. `rev` always increases across replacements."""
    if not isinstance(items, list):
        raise ValueError("`items` must be a list of strings or objects")
    path = checklist_path(folder)
    with patch.hold(path):
        was = load_checklist(folder)
        stamp = _utc()
        kept = list(was["items"]) if append else []
        used = {str(it.get("id", "")) for it in kept if isinstance(it, dict)}
        num = _next_num(kept)
        for raw in items:
            num += 1
            while f"t{num}" in used:
                num += 1
            item = _normalize_item(raw, f"t{num}", by, stamp)
            if item["id"] in used:
                raise ValueError(f"duplicate checklist item id {item['id']!r}")
            used.add(item["id"])
            kept.append(item)
        doc = {
            "version": 1,
            "rev": int(was.get("rev", 0)) + 1,
            "written": stamp,
            "title": str(title).strip() if title is not None else (str(was.get("title", "")) if append else ""),
            "by": str(by or patch.default_by()),
            "items": kept,
        }
        patch.write(path, doc)
    return doc


def add_item(folder, text, by="agent", scene=None, target=None, pin=None, ident=None, note=None, title=None):
    """Appends one item (or updates a pending item with the same `ident`) under lock. Returns (item, doc)."""
    raw = {"text": text}
    if ident is not None:
        raw["id"] = ident
    if scene is not None:
        raw["scene"] = scene
    if target is not None:
        raw["target"] = target
    if pin is not None:
        raw["pin"] = int(pin)
    if note is not None:
        raw["note"] = note
    path = checklist_path(folder)
    with patch.hold(path):
        was = load_checklist(folder)
        stamp = _utc()
        items = list(was["items"])
        num = _next_num(items) + 1
        used = {str(it.get("id", "")) for it in items if isinstance(it, dict)}
        while f"t{num}" in used:
            num += 1
        item = _normalize_item(raw, f"t{num}", by, stamp)
        found = next((it for it in items if isinstance(it, dict) and str(it.get("id", "")) == item["id"]), None)
        if found is not None:
            if found.get("status", "pending") != "pending":
                raise ValueError(f"checklist item {item['id']!r} is already {found.get('status')}: use a new id or `todo check`")
            found.update(item, time=found.get("time", stamp))
            item = found
        else:
            items.append(item)
        doc = {
            "version": 1,
            "rev": int(was.get("rev", 0)) + 1,
            "written": stamp,
            "title": str(title).strip() if title is not None else str(was.get("title", "")),
            "by": str(by or was.get("by") or patch.default_by()),
            "items": items,
        }
        patch.write(path, doc)
    return item, doc


def check_item(folder, ident, status, note=None, fail_pin=None):
    """Updates one item's status under lock (re-reads the file so no other update is lost). Returns (item, doc)."""
    if status not in STATUSES:
        raise ValueError(f"status must be one of {', '.join(STATUSES)}; got {status!r}")
    path = checklist_path(folder)
    with patch.hold(path):
        doc = load_checklist(folder)
        found = next((it for it in doc["items"] if isinstance(it, dict) and str(it.get("id", "")) == str(ident)), None)
        if found is None:
            have = ", ".join(str(it.get("id")) for it in doc["items"] if isinstance(it, dict)) or "none"
            raise ValueError(f"no checklist item {ident!r}; there are: {have}")
        stamp = _utc()
        found["status"] = status
        found["checked"] = stamp
        if note is not None:
            if str(note).strip():
                found["note"] = str(note).strip()
            else:
                found.pop("note", None)
        if fail_pin is not None:
            found["fail_pin"] = int(fail_pin)
        elif status != "failed":
            found.pop("fail_pin", None)
        doc["version"] = 1
        doc["rev"] = int(doc.get("rev", 0)) + 1
        doc["written"] = stamp
        patch.write(path, doc)
    return found, doc


def remove_item(folder, ident):
    """Removes one item from checklist.json under lock. Returns doc."""
    path = checklist_path(folder)
    with patch.hold(path):
        doc = load_checklist(folder)
        before = len(doc["items"])
        doc["items"] = [it for it in doc["items"] if not (isinstance(it, dict) and str(it.get("id", "")) == str(ident))]
        if len(doc["items"]) == before:
            have = ", ".join(str(it.get("id")) for it in doc["items"] if isinstance(it, dict)) or "none"
            raise ValueError(f"no checklist item {ident!r}; there are: {have}")
        doc["version"] = 1
        doc["rev"] = int(doc.get("rev", 0)) + 1
        doc["written"] = _utc()
        patch.write(path, doc)
    return doc


def clear_checklist(folder, by="agent"):
    """Empties the checklist while bumping rev so a running game clears its todo drawer at once."""
    path = checklist_path(folder)
    with patch.hold(path):
        was = load_checklist(folder)
        doc = {
            "version": 1,
            "rev": int(was.get("rev", 0)) + 1,
            "written": _utc(),
            "title": "",
            "by": str(by or patch.default_by()),
            "items": [],
        }
        patch.write(path, doc)
    return doc


def checklist_lines(doc, pending_only=False):
    items = [it for it in (doc.get("items") or []) if isinstance(it, dict)]
    if not items:
        return ["no playtest todo items"]
    c = counts(doc)
    head = f"TODO {doc.get('title') or 'Playtest checklist'}  (rev {doc.get('rev', 0)}: {c['passed']} passed, {c['failed']} failed, {c['skipped']} skipped, {c['pending']} pending)"
    out = [head]
    marks = {"pending": "[ ]", "passed": "[x]", "failed": "[!]", "skipped": "[-]"}
    shown = 0
    for it in items:
        st = str(it.get("status", "pending"))
        if pending_only and st != "pending":
            continue
        shown += 1
        where = f" ({it['scene']})" if it.get("scene") else ""
        ref = []
        if it.get("target"):
            ref.append(f"target {it['target']}")
        if it.get("pin") is not None:
            ref.append(f"pin #{it['pin']}")
        if it.get("fail_pin") is not None:
            ref.append(f"fail_pin #{it['fail_pin']}")
        tail = ("  [" + ", ".join(ref) + "]") if ref else ""
        out.append(f"  {marks.get(st, '[ ]')} {it.get('id', '?')} {st:7}{where}  {it.get('text', '')}{tail}")
        if it.get("note"):
            out.append(f"      note  {it['note']}")
    if shown == 0:
        out.append("  (no pending items)")
    return out
