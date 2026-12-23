#!/usr/bin/env python3
"""handwave.gd's freeform chat inbox (requests.json), agent presence (agent_state.json), and unified event watcher.
Python 3 standard library only.

Pins (annotations.json), proposals (proposals.json) and checklists (checklist.json) remain the core spatial objects.
This module adds:
- requests.json: append-only human/agent chat log (under <file>.lock, re-reading first so concurrent writes merge).
- agent_state.json: single-writer agent presence file checked for both TTL expiry and PID liveness.
- collect_events(): read-only snapshot of human signals since a cursor (messages, pins/moments, proposal decisions,
  checklist failures) and of the game's passive auto-capture shots (bookmarks.json `auto_shots`: arrivals, hitches,
  dark spots).
- listen(): blocking CLI watcher that maintains agent_state.json heartbeats and wakes on any new human signal.

handwave.py (`events`, `listen`, `reply`, `ask`, `agent-status`) and mcp/server.py (`handwave_get_events`,
`handwave_reply`, `handwave_set_agent_status`) are thin layers here.
"""
import os
import re
import time

import bookmarks
import checklist
import mirror
import patch

REQUESTS_FILE = "requests.json"
AGENT_STATE_FILE = "agent_state.json"
SENDERS = ("player", "agent")
AGENT_STATUSES = ("listening", "working", "idle", "offline")
DECIDED_PROPOSALS = ("accepted", "tweaked", "dismissed")
DEFAULT_TTL = 20.0
DEFAULT_POLL_INTERVAL = 0.25
ID_RE = re.compile(r"[\w.-]+")
CURSOR_KEYS = ("m", "pin", "prop", "todo", "shot")  # `shot` is bookmarks.json's shot_seq: a ring that is full still counts up


def requests_path(folder):
    return os.path.join(folder, REQUESTS_FILE)


def agent_state_path(folder):
    return os.path.join(folder, AGENT_STATE_FILE)


def _utc():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


def _next_msg_num(messages):
    nums = [int(m.group(1)) for m in (re.fullmatch(r"m(\d+)", str(x.get("id", ""))) for x in messages if isinstance(x, dict)) if m]
    return max(nums or [0]) + 1


# --- requests.json

def load_requests(folder):
    """Read-only: returns {version, rev, written?, messages} (empty messages when absent)."""
    doc = patch.read(requests_path(folder), {"version": 1, "rev": 0, "messages": []})
    if not isinstance(doc, dict):
        doc = {"version": 1, "rev": 0, "messages": []}
    if not isinstance(doc.get("messages"), list):
        doc["messages"] = []
    doc.setdefault("version", 1)
    doc.setdefault("rev", 0)
    return doc


def append_message(folder, sender, text, by=None, scene=None, target=None, pos=None, camera=None,
                   pin=None, proposal=None, checklist_id=None, reply_to=None, ident=None, views=None):
    """Appends one message to requests.json under <file>.lock (re-reading first so concurrent writes are kept)."""
    if sender not in SENDERS:
        raise ValueError(f"sender must be one of {', '.join(SENDERS)}; got {sender!r}")
    body = str(text or "").strip()
    if not body:
        raise ValueError("message text cannot be empty")
    if ident is not None and not ID_RE.fullmatch(str(ident)):
        raise ValueError(f"message id is letters, digits, '_', '.' and '-', got {ident!r}")
    if pin is not None:
        if isinstance(pin, bool) or not isinstance(pin, int):
            raise ValueError(f"pin must be an integer pin id, got {pin!r}")
    if pos is not None:
        if not isinstance(pos, (list, tuple)) or len(pos) != 3 or any(isinstance(v, bool) or not isinstance(v, (int, float)) for v in pos):
            raise ValueError(f"pos must be [x, y, z], got {pos!r}")
    if camera is not None and not isinstance(camera, dict):
        raise ValueError("camera must be a JSON object")
    if views is not None and (not isinstance(views, list) or any(not isinstance(v, dict) or not v.get("id") for v in views)):
        raise ValueError("views must be a list of {id, name?, image?, light?} objects")

    path = requests_path(folder)
    with patch.hold(path):
        doc = load_requests(folder)
        msgs = [m for m in doc["messages"] if isinstance(m, dict)]
        if reply_to is not None:
            reply_to = str(reply_to).strip()
            if reply_to and not any(str(m.get("id")) == reply_to for m in msgs):
                have = ", ".join(str(m.get("id")) for m in msgs) or "none"
                raise ValueError(f"no message {reply_to!r} in {REQUESTS_FILE}; there are: {have}")
        msg_id = str(ident) if ident is not None else f"m{_next_msg_num(msgs)}"
        if any(str(m.get("id")) == msg_id for m in msgs):
            raise ValueError(f"message id {msg_id!r} already exists in {REQUESTS_FILE}")
        stamp = _utc()
        entry = {
            "id": msg_id,
            "from": sender,
            "by": str(by) if by else ("overlay" if sender == "player" else patch.default_by()),
            "text": body,
            "time": stamp,
        }
        if scene is not None and str(scene).strip():
            entry["scene"] = str(scene).strip()
        if target is not None and str(target).strip():
            entry["target"] = str(target).strip()
        if pos is not None:
            entry["pos"] = [round(float(v), 3) for v in pos]
        if camera is not None:
            entry["camera"] = camera
        if pin is not None:
            entry["pin"] = int(pin)
        if proposal is not None and str(proposal).strip():
            entry["proposal"] = str(proposal).strip()
        if checklist_id is not None and str(checklist_id).strip():
            entry["checklist"] = str(checklist_id).strip()
        if reply_to:
            entry["reply_to"] = reply_to
        if views:
            entry["views"] = views
        msgs.append(entry)
        out = {"version": 1, "rev": int(doc.get("rev", 0)) + 1, "written": stamp, "messages": msgs}
        patch.write(path, out)
    return entry, out


def reply_message(folder, text, reply_to=None, by=None, proposal=None, pin=None, checklist_id=None, scene=None, target=None):
    """Appends an agent reply to requests.json under <file>.lock."""
    return append_message(
        folder, "agent", text, by=by or patch.default_by(), scene=scene, target=target,
        pin=pin, proposal=proposal, checklist_id=checklist_id, reply_to=reply_to,
    )


def request_lines(doc, player_only=False):
    out = []
    for m in doc.get("messages") or []:
        if not isinstance(m, dict):
            continue
        if player_only and m.get("from") != "player":
            continue
        refs = []
        if m.get("reply_to"):
            refs.append(f"re:{m['reply_to']}")
        if m.get("scene"):
            refs.append(f"scene:{m['scene']}")
        if m.get("target"):
            refs.append(f"target:{m['target']}")
        if m.get("pin") is not None:
            refs.append(f"pin:#{m['pin']}")
        if m.get("proposal"):
            refs.append(f"proposal:{m['proposal']}")
        if m.get("checklist"):
            refs.append(f"todo:{m['checklist']}")
        if m.get("views"):
            refs.append(f"views:{len(m['views'])}")
        suffix = f"  [{' '.join(refs)}]" if refs else ""
        out.append(f"{m.get('id')} {m.get('from', '?'):6} ({m.get('by', '?')})  {m.get('text', '')}{suffix}")
    return out or ["no messages"]


# --- agent_state.json

def load_agent_state(folder, now=None):
    """Read-only: checks agent_state.json for freshness (TTL/expires) and PID liveness."""
    path = agent_state_path(folder)
    if not os.path.exists(path):
        return {"live": False, "stale": True, "why": "no agent is listening (no agent_state.json)", "state": None}
    doc = patch.read(path, None)
    if not isinstance(doc, dict) or not doc.get("status"):
        return {"live": False, "stale": True, "why": "agent_state.json is unreadable", "state": None}
    status = str(doc.get("status", ""))
    if status == "offline":
        return {"live": False, "stale": True, "why": "agent is offline", "state": doc}
    pid = doc.get("pid")
    if pid is not None and not mirror.pid_alive(pid):
        return {"live": False, "stale": True, "why": f"agent pid {pid} is no longer running", "state": doc}
    expires = doc.get("expires")
    now_t = time.time() if now is None else float(now)
    if isinstance(expires, (int, float)) and not isinstance(expires, bool) and now_t > float(expires):
        return {"live": False, "stale": True, "why": "agent heartbeat expired", "state": doc}
    return {"live": True, "stale": False, "why": "", "state": doc}


def set_agent_status(folder, status, summary="", by=None, ttl=DEFAULT_TTL, pid=None):
    """Writes agent_state.json atomically under <file>.lock, bumping rev."""
    if status not in AGENT_STATUSES:
        raise ValueError(f"status must be one of {', '.join(AGENT_STATUSES)}; got {status!r}")
    if isinstance(ttl, bool) or not isinstance(ttl, (int, float)) or float(ttl) < 0:
        raise ValueError(f"ttl must be a non-negative number, got {ttl!r}")
    if pid is not None and (isinstance(pid, bool) or not isinstance(pid, int) or int(pid) <= 0):
        raise ValueError(f"pid must be a positive integer, got {pid!r}")
    path = agent_state_path(folder)
    with patch.hold(path):
        was = patch.read(path, {})
        rev = int(was.get("rev", 0) if isinstance(was, dict) else 0) + 1
        stamp = _utc()
        ttl_f = round(float(ttl), 3)
        doc = {
            "version": 1,
            "rev": rev,
            "pid": os.getpid() if pid is None else int(pid),
            "by": str(by or patch.default_by()),
            "status": status,
            "summary": str(summary or "").strip(),
            "ttl": ttl_f,
            "expires": round(time.time() + ttl_f, 3) if status != "offline" else round(time.time(), 3),
            "written": stamp,
        }
        patch.write(path, doc)
    return doc


def agent_state_lines(info):
    st = info.get("state")
    if not info.get("live") or not isinstance(st, dict):
        return [f"AGENT offline ({info.get('why', 'no agent')})"]
    extra = f" — {st['summary']}" if st.get("summary") else ""
    return [f"AGENT {st.get('status')} ({st.get('by', 'agent')}, pid {st.get('pid', '?')}){extra}"]


# --- unified cursor & events

def format_cursor(m=0, pin=0, prop=0, todo=0, shot=0):
    return f"m={int(m)},pin={int(pin)},prop={int(prop)},todo={int(todo)},shot={int(shot)}"


def parse_cursor(text):
    if text is None or str(text).strip() == "":
        return None
    out = {k: 0 for k in CURSOR_KEYS}
    seen = set()
    for part in str(text).strip().split(","):
        if "=" not in part:
            raise ValueError(f"bad cursor {text!r}: expected m=<n>,pin=<id>,prop=<rev>,todo=<rev>,shot=<seq>")
        k, v = part.split("=", 1)
        k = k.strip()
        if k not in out:
            raise ValueError(f"unknown cursor key {k!r} in {text!r}: expected {', '.join(CURSOR_KEYS)}")
        try:
            n = int(v.strip())
        except ValueError:
            raise ValueError(f"cursor {k} must be an integer in {text!r}")
        if n < 0:
            raise ValueError(f"cursor {k} cannot be negative in {text!r}")
        out[k] = n
        seen.add(k)
    if not seen:
        raise ValueError(f"empty cursor {text!r}")
    return out


def _is_player_pin(pin):
    return isinstance(pin, dict) and not patch.is_agent(pin)


def _max_player_pin_id(pins_doc):
    ids = [int(p.get("id", 0)) for p in (pins_doc.get("pins") or []) if _is_player_pin(p) and isinstance(p.get("id"), int)]
    return max(ids or [0])


def _load_all_read_only(folder):
    req = load_requests(folder)
    pins = patch.load_pins(folder)
    props = mirror.load_proposals(folder)
    todo = checklist.load_checklist(folder)
    return req, pins, props, todo


def _shot_seq(folder):
    return int(bookmarks.load_bookmarks(folder).get("shot_seq", 0) or 0)


def _message_event(m):
    ev = {"kind": "message", "id": m.get("id"), "from": m.get("from"), "by": m.get("by"),
          "text": m.get("text", ""), "scene": m.get("scene"), "target": m.get("target"),
          "pin": m.get("pin"), "proposal": m.get("proposal"), "checklist": m.get("checklist"),
          "reply_to": m.get("reply_to"), "time": m.get("time")}
    if m.get("views"):
        ev["views"] = m["views"]
    return ev


def _shot_events(folder, since):
    """The game's passive auto-capture shots newer than `since` (their `seq`), as `capture` events."""
    out = []
    for sh in bookmarks.list_shots(folder, since=since)["auto_shots"]:
        ev = {"kind": "capture", "id": sh.get("seq"), "trigger": sh.get("trigger"), "scene": sh.get("scene", ""),
              "image": sh.get("image"), "image_path": sh.get("image_path"), "time": sh.get("time")}
        for key in ("frame_ms", "perf", "light", "player", "camera"):
            if sh.get(key) is not None:
                ev[key] = sh[key]
        out.append(ev)
    return out


def snapshot_cursor(folder):
    """Read-only: returns the current cursor string for the folder."""
    req, pins, props, todo = _load_all_read_only(folder)
    return format_cursor(
        m=len(req.get("messages") or []),
        pin=_max_player_pin_id(pins),
        prop=int(props.get("rev", 0)),
        todo=int(todo.get("rev", 0)),
        shot=_shot_seq(folder),
    )


def collect_events(folder, since=None, include_agent=False):
    """Read-only: collects human signals (chat messages, player pins/moments, proposal decisions, checklist failures)
    and the game's passive auto-capture shots newer than `since` (or all current open/decided signals when `since`
    is None)."""
    cur = parse_cursor(since) if isinstance(since, str) else since
    req, pins, props, todo = _load_all_read_only(folder)
    msgs = [m for m in (req.get("messages") or []) if isinstance(m, dict)]
    events = []

    start_m = cur["m"] if cur else 0
    for m in msgs[start_m:]:
        if include_agent or m.get("from") == "player":
            events.append(_message_event(m))

    min_pin = cur["pin"] if cur else 0
    for p in pins.get("pins") or []:
        if not _is_player_pin(p):
            continue
        pid = int(p.get("id", 0))
        if pid > min_pin and p.get("status", "open") == "open":
            hit = p.get("hit") or {}
            src = hit.get("src") or {}
            events.append({"kind": "moment" if p.get("kind") == "moment" else "pin", "id": pid,
                           "scene": (p.get("scene") or {}).get("key", ""), "note": p.get("note", ""),
                           "target": src.get("key") or hit.get("path") or "", "tags": p.get("tags") or [],
                           "time": p.get("time")})

    prop_rev = int(props.get("rev", 0))
    if cur is None or prop_rev > cur["prop"]:
        for pr in props.get("proposals") or []:
            if not isinstance(pr, dict):
                continue
            st = pr.get("status", "pending")
            if st in DECIDED_PROPOSALS:
                ev = {"kind": "proposal", "id": pr.get("id"), "status": st, "scene": pr.get("scene", ""),
                      "note": pr.get("note", ""), "decided": pr.get("decided")}
                if pr.get("reason"):
                    ev["reason"] = pr["reason"]
                if pr.get("tweaked_patch"):
                    ev["tweaked_patch"] = pr["tweaked_patch"]
                    ev["tweaked_at"] = pr.get("tweaked_at")
                events.append(ev)

    todo_rev = int(todo.get("rev", 0))
    if cur is None or todo_rev > cur["todo"]:
        for it in todo.get("items") or []:
            if not isinstance(it, dict):
                continue
            if it.get("status") == "failed":
                ev = {"kind": "checklist", "id": it.get("id"), "status": "failed", "text": it.get("text", ""),
                      "scene": it.get("scene"), "target": it.get("target"), "note": it.get("note"),
                      "fail_pin": it.get("fail_pin"), "checked": it.get("checked")}
                events.append(ev)

    events.extend(_shot_events(folder, cur["shot"] if cur else 0))
    next_cursor = format_cursor(m=len(msgs), pin=_max_player_pin_id(pins), prop=prop_rev, todo=todo_rev, shot=_shot_seq(folder))
    return {
        "cursor": next_cursor,
        "count": len(events),
        "events": events,
        "requests_rev": int(req.get("rev", 0)),
        "agent": load_agent_state(folder),
    }


def _prop_sig(props_doc):
    out = {}
    for pr in props_doc.get("proposals") or []:
        if isinstance(pr, dict) and pr.get("id"):
            out[str(pr["id"])] = (pr.get("status"), pr.get("decided"), pr.get("reason"), pr.get("tweaked_at"))
    return out


def _todo_sig(todo_doc):
    out = {}
    for it in todo_doc.get("items") or []:
        if isinstance(it, dict) and it.get("id"):
            out[str(it["id"])] = (it.get("status"), it.get("note"), it.get("fail_pin"))
    return out


def _diff_live_events(folder, base_m, base_pin, base_props, base_todo, base_shot=0):
    """Exact in-memory diff used by listen() so only truly new human signals wake the watcher."""
    req, pins, props, todo = _load_all_read_only(folder)
    msgs = [m for m in (req.get("messages") or []) if isinstance(m, dict)]
    events = []
    for m in msgs[base_m:]:
        if m.get("from") == "player":
            events.append(_message_event(m))
    for p in pins.get("pins") or []:
        if _is_player_pin(p) and int(p.get("id", 0)) > base_pin and p.get("status", "open") == "open":
            hit = p.get("hit") or {}
            src = hit.get("src") or {}
            events.append({"kind": "moment" if p.get("kind") == "moment" else "pin", "id": int(p["id"]),
                           "scene": (p.get("scene") or {}).get("key", ""), "note": p.get("note", ""),
                           "target": src.get("key") or hit.get("path") or "", "tags": p.get("tags") or [],
                           "time": p.get("time")})
    cur_props = _prop_sig(props)
    for pr in props.get("proposals") or []:
        if not isinstance(pr, dict) or not pr.get("id"):
            continue
        pid = str(pr["id"])
        st = pr.get("status", "pending")
        if st in DECIDED_PROPOSALS and cur_props.get(pid) != base_props.get(pid):
            ev = {"kind": "proposal", "id": pid, "status": st, "scene": pr.get("scene", ""),
                  "note": pr.get("note", ""), "decided": pr.get("decided")}
            if pr.get("reason"):
                ev["reason"] = pr["reason"]
            if pr.get("tweaked_patch"):
                ev["tweaked_patch"] = pr["tweaked_patch"]
                ev["tweaked_at"] = pr.get("tweaked_at")
            events.append(ev)
    cur_todo = _todo_sig(todo)
    for it in todo.get("items") or []:
        if not isinstance(it, dict) or not it.get("id"):
            continue
        tid = str(it["id"])
        if it.get("status") == "failed" and cur_todo.get(tid) != base_todo.get(tid):
            events.append({"kind": "checklist", "id": tid, "status": "failed", "text": it.get("text", ""),
                           "scene": it.get("scene"), "target": it.get("target"), "note": it.get("note"),
                           "fail_pin": it.get("fail_pin"), "checked": it.get("checked")})
    events.extend(_shot_events(folder, base_shot))
    cursor = format_cursor(m=len(msgs), pin=_max_player_pin_id(pins), prop=int(props.get("rev", 0)), todo=int(todo.get("rev", 0)),
                           shot=_shot_seq(folder))
    return events, cursor


def _wake_summary(events):
    if len(events) == 1:
        ev = events[0]
        kind = ev.get("kind", "event")
        ident = ev.get("id", "")
        if kind == "pin":
            return f"Handling pin #{ident}"
        if kind == "moment":
            return f"Handling moment #{ident}"
        if kind == "capture":
            return f"Looking at {ev.get('trigger', 'auto')} shot #{ident}"
        return f"Handling {kind} {ident}".strip()
    return f"Handling {len(events)} events"


def listen(folder, timeout=600.0, interval=DEFAULT_POLL_INTERVAL, since=None, by=None, summary="", ttl=DEFAULT_TTL):
    """Blocks until a human signal arrives or `timeout` seconds elapse, keeping agent_state.json alive."""
    if isinstance(timeout, bool) or not isinstance(timeout, (int, float)) or float(timeout) < 0:
        raise ValueError(f"timeout must be a non-negative number, got {timeout!r}")
    if isinstance(interval, bool) or not isinstance(interval, (int, float)) or float(interval) <= 0:
        raise ValueError(f"interval must be > 0, got {interval!r}")
    writer = by or patch.default_by()
    cur = parse_cursor(since) if since else None
    set_agent_status(folder, "listening", summary=summary or "Waiting for playtest input", by=writer, ttl=ttl)
    try:
        if cur is not None:
            got = collect_events(folder, since=cur, include_agent=False)
            if got["events"]:
                set_agent_status(folder, "working", summary=_wake_summary(got["events"]), by=writer, ttl=ttl)
                return {"timed_out": False, "count": len(got["events"]), "events": got["events"], "cursor": got["cursor"]}
        req, pins, props, todo = _load_all_read_only(folder)
        base_m = cur["m"] if cur is not None else len([m for m in (req.get("messages") or []) if isinstance(m, dict)])
        base_pin = cur["pin"] if cur is not None else _max_player_pin_id(pins)
        base_props = _prop_sig(props)
        base_todo = _todo_sig(todo)
        base_shot = cur["shot"] if cur is not None else _shot_seq(folder)
        deadline = time.monotonic() + float(timeout)
        beat_every = max(0.5, float(ttl) / 3.0) if float(ttl) > 0 else 5.0
        next_beat = time.monotonic() + beat_every
        while True:
            events, cursor = _diff_live_events(folder, base_m, base_pin, base_props, base_todo, base_shot)
            if events:
                set_agent_status(folder, "working", summary=_wake_summary(events), by=writer, ttl=ttl)
                return {"timed_out": False, "count": len(events), "events": events, "cursor": cursor}
            now_m = time.monotonic()
            if now_m >= deadline:
                set_agent_status(folder, "idle", summary="Listen timed out", by=writer, ttl=ttl)
                return {"timed_out": True, "count": 0, "events": [], "cursor": cursor}
            if now_m >= next_beat:
                set_agent_status(folder, "listening", summary=summary or "Waiting for playtest input", by=writer, ttl=ttl)
                next_beat = now_m + beat_every
            time.sleep(min(float(interval), max(0.01, deadline - now_m)))
    except KeyboardInterrupt:
        set_agent_status(folder, "offline", summary="Listener stopped", by=writer, ttl=0.0)
        raise


def event_lines(got):
    out = []
    if "agent" in got:
        out.extend(agent_state_lines(got["agent"]))
    events = got.get("events") or []
    for ev in events:
        kind = ev.get("kind")
        if kind == "message":
            ref = f"  re:{ev['reply_to']}" if ev.get("reply_to") else ""
            sc = f"  [{ev['scene']}]" if ev.get("scene") else ""
            tgt = f"  target:{ev['target']}" if ev.get("target") else ""
            views = f"  views:{len(ev['views'])}" if ev.get("views") else ""
            out.append(f"MSG   {ev.get('id')} ({ev.get('from')}) {ev.get('text', '')}{sc}{tgt}{ref}{views}")
            for v in ev.get("views") or []:
                light = v.get("light") if isinstance(v.get("light"), dict) else {}
                ls = f"  light {light.get('total', '?')} {light.get('verdict', '')}".rstrip() if light else ""
                out.append(f"      view [{v.get('id')}] {v.get('name', '')}  {v.get('image') or '(headless)'}{ls}")
        elif kind in ("pin", "moment"):
            tag = "MOMENT" if kind == "moment" else "PIN   "
            sc = f"  [{ev['scene']}]" if ev.get("scene") else ""
            tgt = f"  target:{ev['target']}" if ev.get("target") else ""
            out.append(f"{tag} #{ev.get('id')} {ev.get('note') or '(no note)'}{sc}{tgt}")
        elif kind == "proposal":
            extra = ""
            if ev.get("reason"):
                extra += f"  reason: {ev['reason']}"
            if ev.get("tweaked_patch"):
                extra += f"  tweaked: {patch.count_words(ev['tweaked_patch'])}"
            out.append(f"PROP  {ev.get('id')} {ev.get('status')} [{ev.get('scene', '')}] {ev.get('note', '')}{extra}")
        elif kind == "checklist":
            pin_s = f"  fail_pin:#{ev['fail_pin']}" if ev.get("fail_pin") is not None else ""
            note_s = f"  note: {ev['note']}" if ev.get("note") else ""
            out.append(f"TODO  {ev.get('id')} failed  {ev.get('text', '')}{pin_s}{note_s}")
        elif kind == "capture":
            out.append(bookmarks.shot_line(dict(ev, seq=ev.get("id"))))
    if not events:
        out.append("NOTE  no new events" + (" (timed out)" if got.get("timed_out") else ""))
    out.append(f"CURSOR {got.get('cursor', '')}")
    return out
