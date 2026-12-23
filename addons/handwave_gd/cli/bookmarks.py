#!/usr/bin/env python3
"""handwave.gd's Camera Bookmarks (bookmarks.json), the agent's side. Python 3 standard library only.

bookmarks.json holds saved hero camera angles per scene, their latest HUD-less captures and center light readings,
optional `view` / `capture` requests for a running game, the passive auto-capture policy (`auto_capture`) and its
ring of quiet shots (`auto_shots`, `captures/auto-<NNN>.png`, numbered by the monotonic `shot_seq`).

Every read and write goes through patch.py's file protocol (<file>.lock, .tmp + rename, monotonic rev).
Every writer carries the top-level keys it does not change, so no writer drops another's data.
handwave.py (`bookmarks`) and mcp/server.py (`handwave_list_bookmarks`, `handwave_set_bookmark`,
`handwave_view_bookmark`, `handwave_capture_bookmarks`, `handwave_set_auto_capture`) are thin layers on these functions.
"""
import os
import re
import time

import mirror
import patch

BOOKMARKS_FILE = "bookmarks.json"
CAPTURE_DIR = "captures"
REQUEST_KINDS = ("view", "capture")
REQUEST_TTL_S = 30.0  # handwave_bookmarks.gd (REQUEST_TTL_S) is the same: change both
ID_RE = re.compile(r"[a-zA-Z0-9][a-zA-Z0-9._-]{0,47}")
AUTO_TRIGGERS = ("enter", "hitch", "dark")  # handwave_bookmarks.gd (AUTO_TRIGGERS) is the same: change both
AUTO_DEFAULTS = {  # handwave_bookmarks.gd (AUTO_DEFAULTS) is the same: change both
    "on_enter": False, "on_hitch": False, "on_dark": False,
    "hitch_ms": 33.0, "hitch_cooldown_s": 5.0,
    "dark_s": 1.5, "dark_cooldown_s": 10.0, "dark_move_m": 3.0,
    "max_shots": 20,
}
AUTO_LIMITS = {"hitch_ms": (5.0, 1000.0), "hitch_cooldown_s": (0.5, 600.0), "dark_s": (0.5, 60.0),
               "dark_cooldown_s": (1.0, 600.0), "dark_move_m": (0.0, 100.0), "max_shots": (1, 200)}


def bookmarks_path(folder):
    return os.path.join(folder, BOOKMARKS_FILE)


def _utc():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def slugify(name, existing=None):
    """Stable kebab-case slug from a bookmark name, made unique against `existing` ids."""
    existing = set(existing or ())
    raw = re.sub(r"[^a-z0-9]+", "-", str(name or "").strip().lower()).strip("-")[:32]
    base = raw or "view"
    if base not in existing:
        return base
    n = 2
    while f"{base}-{n}" in existing:
        n += 1
    return f"{base}-{n}"


def _clean_vec3(v, field):
    if not isinstance(v, (list, tuple)) or len(v) != 3 or any(isinstance(x, bool) or not isinstance(x, (int, float)) for x in v):
        raise ValueError(f"`{field}` must be a 3-number array [x, y, z], got {v!r}")
    return [round(float(x), 3) for x in v]


def _clean_camera(camera):
    if not isinstance(camera, dict):
        raise ValueError("`camera` must be an object with position/pos and rot_deg or basis")
    out = {}
    pos = camera.get("position", camera.get("pos"))
    if pos is not None:
        out["position"] = _clean_vec3(pos, "camera.position")
    rot = camera.get("rot_deg")
    if rot is not None:
        out["rot_deg"] = _clean_vec3(rot, "camera.rot_deg")
    basis = camera.get("basis")
    if basis is not None:
        if not isinstance(basis, (list, tuple)) or len(basis) != 3:
            raise ValueError("`camera.basis` must be 3 vectors [[x],[y],[z]]")
        out["basis"] = [_clean_vec3(axis, "camera.basis") for axis in basis]
    if "position" not in out and "rot_deg" not in out and "basis" not in out:
        raise ValueError("`camera` needs at least `position` (or `pos`) and `rot_deg` (or `basis`)")
    if camera.get("fov") is not None:
        if isinstance(camera["fov"], bool) or not isinstance(camera["fov"], (int, float)):
            raise ValueError("`camera.fov` must be a number")
        out["fov"] = round(float(camera["fov"]), 2)
    proj = camera.get("projection")
    if proj is not None:
        if proj not in ("perspective", "orthogonal"):
            raise ValueError(f"`camera.projection` must be perspective or orthogonal, got {proj!r}")
        out["projection"] = proj
    if camera.get("size") is not None:
        if isinstance(camera["size"], bool) or not isinstance(camera["size"], (int, float)):
            raise ValueError("`camera.size` must be a number")
        out["size"] = round(float(camera["size"]), 3)
    return out


def load_bookmarks(folder):
    """Read-only: returns {version, rev, written?, bookmarks, request?, last_capture?}."""
    doc = patch.read(bookmarks_path(folder), {"version": 1, "rev": 0, "bookmarks": []})
    if not isinstance(doc, dict):
        doc = {"version": 1, "rev": 0, "bookmarks": []}
    if not isinstance(doc.get("bookmarks"), list):
        doc["bookmarks"] = []
    doc.setdefault("version", 1)
    doc.setdefault("rev", 0)
    return doc


def _next_doc(doc, stamp, **fields):
    """The doc to write: every top-level key carried over (another writer's `auto_capture`, `auto_shots`,
    `request`, `last_capture`), `rev` one up, and the fields this write changes."""
    out = {k: v for k, v in doc.items() if k not in ("version", "rev", "written")}
    out = {"version": 1, "rev": int(doc.get("rev", 0)) + 1, "written": stamp, **out}
    out.update(fields)
    return out


def auto_config(doc):
    """The passive auto-capture policy: the file's `auto_capture` over AUTO_DEFAULTS (plus the game's `unattended`)."""
    cfg = dict(AUTO_DEFAULTS)
    got = doc.get("auto_capture") if isinstance(doc.get("auto_capture"), dict) else {}
    for k, v in got.items():
        if k in cfg or k == "unattended":
            cfg[k] = v
    cfg.setdefault("unattended", False)
    return cfg


def is_stale(bm, patch_rev):
    """A view is stale when it was never captured, or the patch changed since its capture (a headless capture with
    no image counts as captured)."""
    cap = bm.get("capture") if isinstance(bm, dict) else None
    if not isinstance(cap, dict):
        return True
    return int(cap.get("patch_rev", 0) or 0) < int(patch_rev or 0)


def _shot_rows(folder, doc, since=0):
    rows = []
    for sh in doc.get("auto_shots") or []:
        if not isinstance(sh, dict) or int(sh.get("seq", 0) or 0) <= int(since or 0):
            continue
        row = dict(sh, seq=int(sh.get("seq", 0) or 0))
        if row.get("image"):
            row["image_path"] = os.path.join(folder, row["image"])
        rows.append(row)
    return rows


def list_shots(folder, since=0):
    """Read-only: the passive auto-capture ring, newer than `since` (a shot's `seq`)."""
    doc = load_bookmarks(folder)
    return {"shot_seq": int(doc.get("shot_seq", 0) or 0), "auto_capture": auto_config(doc),
            "auto_shots": _shot_rows(folder, doc, since)}


def _clean_auto_value(key, value):
    if key in ("on_enter", "on_hitch", "on_dark"):
        if not isinstance(value, bool):
            raise ValueError(f"`{key}` must be true or false, got {value!r}")
        return value
    if key not in AUTO_LIMITS:
        raise ValueError(f"unknown auto-capture setting {key!r}; settings: {', '.join(k for k in AUTO_DEFAULTS)}")
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"`{key}` must be a number, got {value!r}")
    lo, hi = AUTO_LIMITS[key]
    if not lo <= float(value) <= hi:
        raise ValueError(f"`{key}` must be between {lo:g} and {hi:g}, got {value!r}")
    return int(value) if key == "max_shots" else round(float(value), 3)


def set_auto_capture(folder, changes=None):
    """Turns the passive criteria on or off and tunes them, under <file>.lock. With no changes it reads and writes
    nothing. `unattended` is the game's alone (the Views panel's toggle or the project setting): it is refused here,
    so an agent cannot lift the gate that keeps a capture from taking the camera of a person at play."""
    changes = dict(changes or {})
    if "unattended" in changes:
        raise ValueError("`unattended` is set in the game (Views > Unattended, or handwave/bookmarks/unattended_capture), not by an agent")
    clean = {k: _clean_auto_value(k, v) for k, v in changes.items()}
    if not clean:
        info = list_shots(folder)
        info.update({"wrote": False, "rev": int(load_bookmarks(folder).get("rev", 0))})
        return info
    path = bookmarks_path(folder)
    with patch.hold(path):
        doc = load_bookmarks(folder)
        cfg = dict(doc.get("auto_capture") if isinstance(doc.get("auto_capture"), dict) else {})
        cfg.update(clean)
        out = _next_doc(doc, _utc(), auto_capture=cfg)
        patch.write(path, out)
    return {"shot_seq": int(out.get("shot_seq", 0) or 0), "auto_capture": auto_config(out),
            "auto_shots": _shot_rows(folder, out), "wrote": True, "rev": out["rev"]}


def list_bookmarks(folder, scene=None):
    """Read-only list of bookmarks, optionally filtered to one scene key, with resolved image paths."""
    doc = load_bookmarks(folder)
    patch_rev = int(patch.load_patch(folder).get("rev", 0) or 0)
    rows = []
    for bm in doc["bookmarks"]:
        if not isinstance(bm, dict) or not bm.get("id"):
            continue
        sc = bm.get("scene") if isinstance(bm.get("scene"), dict) else {}
        if scene and sc.get("key") != scene:
            continue
        row = dict(bm)
        cap = bm.get("capture")
        if isinstance(cap, dict) and cap.get("image"):
            row["image_path"] = os.path.join(folder, cap["image"])
        row["stale"] = is_stale(bm, patch_rev)
        rows.append(row)
    shots = [sh for sh in _shot_rows(folder, doc) if not scene or sh.get("scene") == scene]
    return {
        "rev": int(doc.get("rev", 0)),
        "written": doc.get("written"),
        "count": len(rows),
        "stale": sum(1 for r in rows if r["stale"]),
        "patch_rev": patch_rev,
        "bookmarks": rows,
        "request": doc.get("request"),
        "last_capture": doc.get("last_capture"),
        "auto_capture": auto_config(doc),
        "shot_seq": int(doc.get("shot_seq", 0) or 0),
        "auto_shots": shots,
    }


def find_bookmark(doc, ident):
    key = str(ident or "").strip()
    if not key:
        return None
    for bm in doc.get("bookmarks") or []:
        if isinstance(bm, dict) and str(bm.get("id", "")) == key:
            return bm
    low = key.lower()
    for bm in doc.get("bookmarks") or []:
        if isinstance(bm, dict) and str(bm.get("name", "")).strip().lower() == low:
            return bm
    return None


def upsert_bookmark(folder, name, scene=None, camera=None, ident=None, note="", by=None,
                    scene_file=None, place=None, room=None):
    """Add or update a camera bookmark under <file>.lock.
    If `scene` or `camera` is omitted, falls back to the running game's `live_state.json`.
    """
    label = str(name or "").strip()
    if not label:
        raise ValueError("bookmark `name` cannot be empty")
    if ident is not None:
        ident = str(ident).strip()
        if not ident or not ID_RE.fullmatch(ident):
            raise ValueError(f"bookmark `id` must match {ID_RE.pattern}, got {ident!r}")

    if not scene or camera is None:
        live = mirror.load_state(folder).get("state") or {}
        if not scene:
            sc_live = live.get("scene") if isinstance(live.get("scene"), dict) else {}
            scene = sc_live.get("key")
            scene_file = scene_file or sc_live.get("file")
            place = place or sc_live.get("place")
        if camera is None and isinstance(live.get("camera"), dict):
            camera = live["camera"]

    scene_key = str(scene or "").strip()
    if not scene_key:
        raise ValueError("`scene` is required when live_state.json has no active scene")
    if camera is None:
        raise ValueError("`camera` is required when live_state.json has no active camera")
    cam_clean = _clean_camera(camera)

    path = bookmarks_path(folder)
    with patch.hold(path):
        doc = load_bookmarks(folder)
        items = [b for b in doc["bookmarks"] if isinstance(b, dict) and b.get("id")]
        existing_ids = {str(b["id"]) for b in items}
        bm_id = ident if ident is not None else slugify(label, existing_ids)
        stamp = _utc()
        scene_obj = {"key": scene_key}
        if scene_file:
            scene_obj["file"] = str(scene_file)
        if place:
            scene_obj["place"] = str(place)
        if room is not None:
            scene_obj["room"] = room

        entry = {
            "id": bm_id,
            "name": label,
            "scene": scene_obj,
            "camera": cam_clean,
            "note": str(note or "").strip(),
            "by": str(by or patch.default_by()),
            "time": stamp,
        }
        updated = False
        for i, old in enumerate(items):
            if str(old.get("id")) == bm_id:
                if not entry["note"] and old.get("note"):
                    entry["note"] = old["note"]
                if isinstance(old.get("capture"), dict) and old.get("camera") == cam_clean:
                    entry["capture"] = old["capture"]  # a new pose makes the old picture a lie: it goes, and the view is stale
                items[i] = entry
                updated = True
                break
        if not updated:
            items.append(entry)
        out = _next_doc(doc, stamp, bookmarks=items)
        patch.write(path, out)
    return entry, out, updated


def remove_bookmark(folder, ident):
    """Remove a bookmark by id (or exact name) under <file>.lock."""
    path = bookmarks_path(folder)
    with patch.hold(path):
        doc = load_bookmarks(folder)
        items = [b for b in doc["bookmarks"] if isinstance(b, dict) and b.get("id")]
        target = find_bookmark({"bookmarks": items}, ident)
        if target is None:
            have = ", ".join(str(b["id"]) for b in items) or "none"
            raise ValueError(f"no bookmark {ident!r} in {BOOKMARKS_FILE}; there are: {have}")
        gone_id = str(target["id"])
        kept = [b for b in items if str(b["id"]) != gone_id]
        out = _next_doc(doc, _utc(), bookmarks=kept)
        patch.write(path, out)
    return target, out


def _write_request(folder, kind, ident=None, scene=None, ttl=REQUEST_TTL_S, auto_frame=False):
    if kind not in REQUEST_KINDS:
        raise ValueError(f"request kind must be one of {', '.join(REQUEST_KINDS)}; got {kind!r}")
    if isinstance(ttl, bool) or not isinstance(ttl, (int, float)) or float(ttl) <= 0:
        raise ValueError(f"ttl must be a positive number, got {ttl!r}")
    path = bookmarks_path(folder)
    with patch.hold(path):
        doc = load_bookmarks(folder)
        items = [b for b in doc["bookmarks"] if isinstance(b, dict) and b.get("id")]
        chosen = None
        if ident is not None and str(ident).strip():
            chosen = find_bookmark({"bookmarks": items}, ident)
            if chosen is None:
                have = ", ".join(str(b["id"]) for b in items) or "none"
                raise ValueError(f"no bookmark {ident!r} in {BOOKMARKS_FILE}; there are: {have}")
        elif kind == "view":
            raise ValueError("`id` is required to view a bookmark")
        # A capture of a scene with no views is fine: the game frames starter views (Entry, Wide, Hero Light,
        # Darkest Spot) first, so nobody meets an empty wall.

        prev_req = doc.get("request") if isinstance(doc.get("request"), dict) else {}
        req_rev = int(prev_req.get("rev", 0)) + 1
        stamp = _utc()
        req = {
            "rev": req_rev,
            "kind": kind,
            "id": str(chosen["id"]) if chosen is not None else None,
            "scene": str(scene).strip() if scene else (str((chosen.get("scene") or {}).get("key", "")) if chosen else None),
            "written": stamp,
            "expires": round(time.time() + float(ttl), 3),
        }
        if auto_frame:
            req["auto_frame"] = True
        out = _next_doc(doc, stamp, bookmarks=items, request=req)
        patch.write(path, out)
    return req, chosen, out


def request_view(folder, ident, ttl=REQUEST_TTL_S):
    """Ask the running game to jump StageCam to a saved bookmark."""
    return _write_request(folder, "view", ident=ident, ttl=ttl)


def request_capture(folder, scene=None, ident=None, ttl=REQUEST_TTL_S, wait=False, timeout=15.0, interval=0.2, auto_frame=False):
    """Ask the running game to capture HUD-less screenshots + center light readings for bookmarks.
    `auto_frame`: frame the starter views again first (a scene with no views gets them anyway).
    With `wait=True`, polls bookmarks.json until `last_capture.req_rev >= req.rev` or `timeout` elapses. A game whose
    player is at play holds the request (`request.status` "deferred") and asks them first: the result then says
    `deferred`, and a `last_capture` with `status` "expired" says nobody let it run before `expires`.
    """
    req, chosen, doc = _write_request(folder, "capture", ident=ident, scene=scene, ttl=ttl, auto_frame=auto_frame)
    if not wait:
        return {"request": req, "completed": False, "last_capture": doc.get("last_capture"), "bookmarks": list_bookmarks(folder, scene=scene)["bookmarks"]}
    deadline = time.time() + max(0.1, float(timeout))
    sleep_s = max(0.05, float(interval))
    while True:
        cur = load_bookmarks(folder)
        lc = cur.get("last_capture")
        if isinstance(lc, dict) and int(lc.get("req_rev", 0)) >= int(req["rev"]):
            items = []
            for it in lc.get("items") or []:
                if isinstance(it, dict):
                    row = dict(it)
                    if row.get("image"):
                        row["image_path"] = os.path.join(folder, row["image"])
                    items.append(row)
            lc_out = dict(lc, items=items)
            return {"request": req, "completed": True, "last_capture": lc_out,
                    "bookmarks": list_bookmarks(folder, scene=scene or req.get("scene"))["bookmarks"]}
        if time.time() >= deadline:
            cur_req = cur.get("request") if isinstance(cur.get("request"), dict) else {}
            held = int(cur_req.get("rev", 0)) == int(req["rev"]) and cur_req.get("status") == "deferred"
            return {"request": req, "completed": False, "timed_out": True, "deferred": held,
                    "why": cur_req.get("why") if held else "no running game took the request",
                    "last_capture": cur.get("last_capture"),
                    "bookmarks": list_bookmarks(folder, scene=scene or req.get("scene"))["bookmarks"]}
        time.sleep(min(sleep_s, max(0.02, deadline - time.time())))


def shot_line(sh):
    """One passive shot as a line: `SHOT #7 hitch [Main] 48.2 ms captures/auto-007.png`."""
    trig = sh.get("trigger", "?")
    extra = ""
    if trig == "hitch" and isinstance(sh.get("frame_ms"), (int, float)):
        extra = f" {sh['frame_ms']:g} ms"
        perf = sh.get("perf") if isinstance(sh.get("perf"), dict) else {}
        if perf:
            extra += f" (draws {perf.get('draw_calls', '?')}, nodes+ {perf.get('nodes_added', '?')})"
    elif trig == "dark" and isinstance(sh.get("light"), dict):
        extra = f" light {sh['light'].get('total', '?')} {sh['light'].get('verdict', '')}".rstrip()
    img = sh.get("image_path") or sh.get("image") or "(headless)"
    return f"SHOT  #{sh.get('seq')} {trig} [{sh.get('scene', '')}]{extra} {img}"


def auto_lines(info):
    cfg = info.get("auto_capture") or auto_config({})
    on = [t for t in AUTO_TRIGGERS if cfg.get(f"on_{t}")]
    out = [f"AUTO  {', '.join(on) if on else 'off'}  (hitch > {cfg['hitch_ms']:g} ms, cooldowns {cfg['hitch_cooldown_s']:g}s/"
           f"{cfg['dark_cooldown_s']:g}s, ring {cfg['max_shots']}, unattended {'on' if cfg.get('unattended') else 'off'})"]
    out.extend(shot_line(sh) for sh in info.get("auto_shots") or [])
    return out


def bookmark_lines(info):
    rows = info.get("bookmarks") or []
    out = []
    if not rows:
        out.append("no bookmarks (a capture frames starter views: Entry, Wide, Hero Light, Darkest Spot)")
    elif info.get("stale"):
        out.append(f"STALE {info['stale']} of {len(rows)} view(s) not captured since patch rev {info.get('patch_rev', 0)}")
    for idx, bm in enumerate(rows, 1):
        sc = bm.get("scene") if isinstance(bm.get("scene"), dict) else {}
        cam = bm.get("camera") if isinstance(bm.get("camera"), dict) else {}
        pos = cam.get("position", cam.get("pos")) or []
        pos_s = ",".join(f"{float(v):g}" for v in pos) if len(pos) == 3 else "?"
        fov = cam.get("fov")
        fov_s = f" fov {fov:g}" if isinstance(fov, (int, float)) else ""
        note = f"  — {bm['note']}" if bm.get("note") else ""
        mark = " (stale)" if bm.get("stale") else ""
        out.append(f"{idx}. [{bm.get('id')}] {bm.get('name', '?')}{mark}  scene {sc.get('key', '?')}  pos {pos_s}{fov_s}{note}")
        cap = bm.get("capture")
        if isinstance(cap, dict):
            img = bm.get("image_path") or cap.get("image") or "(headless)"
            light = cap.get("light") if isinstance(cap.get("light"), dict) else {}
            light_s = f"  light {light.get('total', '?')} {light.get('verdict', '')}".rstrip() if light else ""
            out.append(f"     captured {cap.get('captured_at', '?')}  img {img}{light_s}")
    if info.get("auto_shots") or any((info.get("auto_capture") or {}).get(f"on_{t}") for t in AUTO_TRIGGERS):
        out.extend(auto_lines(info))
    return out
