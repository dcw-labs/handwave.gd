#!/usr/bin/env python3
"""tscn.py: a section-preserving patcher for Godot 4 text scenes (.tscn), stdlib only.

It is not a full parser. A .tscn is a list of sections: a `[header ...]` line, then `name = value` lines (a value
may span lines). This module finds one section and edits inside it. Every line it does not edit keeps its bytes:
no re-ordering, no id renumbering, no re-formatting.

  scene = Scene(text)
  node = scene.node("Props/Crate")                 a Section, or None ("." is the root)
  node.set("visible", "false")                     replace the property's lines, or add one after the last
  scene.set_world(node, pos=[1, 0, 2], rot_deg=[0, 90, 0], scale=None)
  scene.add_ext_resource("PackedScene", "res://props/crate.glb", uid="uid://...")  ->  "3_hw1"
  scene.add_node("Lamp", "OmniLight3D", "Lights", ["light_energy = 2.0"])
  scene.dump()                                     the text again

promote_section() turns one scene's part of handwave_patch.json into such edits (handwave.py promote).
World values of the patch (pos, rot_deg) become the node's local `transform` through the transforms of its
parents in this file. A parent that is inside an instanced sub-scene is not in this file: such a node is left alone
and reported.
"""
import json
import math
import os
import re

HEADER_RE = re.compile(r"^\[(\w+)(.*)\]\s*$")
VALUE = r'"(?:[^"\\]|\\.)*"|\w+\("[^"]*"\)|\[[^\]]*\]|[^\s\]]+'
ATTR_RE = re.compile(r"(\w+)=(" + VALUE + ")")
PROP_RE = re.compile(r"^([A-Za-z_][\w/.:\- ]*?)\s*=\s*(.*)$")
POS_TOLERANCE = 0.0051  # a key holds the position to two decimals
TYPES = {".tscn": "PackedScene", ".scn": "PackedScene", ".glb": "PackedScene", ".gltf": "PackedScene",
         ".png": "Texture2D", ".jpg": "Texture2D", ".jpeg": "Texture2D", ".webp": "Texture2D", ".svg": "Texture2D"}
PARENTS = {"light": ("Lights", "Lighting", "Lamps"), "prop": ("Props", "Objects"), "actor": ("Actors", "NPCs", "Characters"),
           "zone": ("Zones", "Triggers", "Areas")}
BEHAVIOR_META = "metadata/handwave_behavior"
WAYPOINT_META = "metadata/handwave_waypoints"
EXPORT_RE = re.compile(r"^@export[^\n]*?\bvar\s+(\w+)", re.M)
IDENTITY = ([[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]], [0.0, 0.0, 0.0])


# --- numbers and transforms (a basis is three rows; Godot writes Transform3D as the basis's rows, then the origin)

def num(v):
    """A number as the scene format writes it inside a constructor: six decimals at most, no trailing zeros."""
    s = f"{float(v):.6f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def real(v):
    """A float property's value: always with a point."""
    s = num(v)
    return s if "." in s else s + ".0"


def fmt_transform(xf):
    basis, origin = xf
    return "Transform3D(" + ", ".join(num(v) for row in basis for v in row) + ", " + ", ".join(num(v) for v in origin) + ")"


def parse_transform(text):
    m = re.match(r"\s*Transform3D\(([^)]*)\)", text)
    if not m:
        return None
    t = [float(x) for x in m.group(1).split(",")]
    if len(t) != 12:
        return None
    return ([t[0:3], t[3:6], t[6:9]], t[9:12])


def parse_vector2(text):
    m = re.match(r"\s*Vector2\(([^)]*)\)", text)
    parts = [float(x) for x in m.group(1).split(",")] if m else []
    return parts if len(parts) == 2 else None


def parse_vector(text):
    m = re.match(r"\s*Vector3\(([^)]*)\)", text)
    parts = [float(x) for x in m.group(1).split(",")] if m else []
    return parts if len(parts) == 3 else None


def mat_mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]


def mat_vec(a, v):
    return [sum(a[i][k] * v[k] for k in range(3)) for i in range(3)]


def mat_inv(m):
    (a, b, c), (d, e, f), (g, h, i) = m
    det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
    if abs(det) < 1e-12:
        raise ValueError("a transform with no inverse (a zero scale)")
    return [[(e * i - f * h) / det, (c * h - b * i) / det, (b * f - c * e) / det],
            [(f * g - d * i) / det, (a * i - c * g) / det, (c * d - a * f) / det],
            [(d * h - e * g) / det, (b * g - a * h) / det, (a * e - b * d) / det]]


def xf_mul(a, b):
    return (mat_mul(a[0], b[0]), [x + y for x, y in zip(mat_vec(a[0], b[1]), a[1])])


def xf_inv(a):
    inv = mat_inv(a[0])
    return (inv, [-v for v in mat_vec(inv, a[1])])


def col_scale(basis):
    return [math.sqrt(sum(basis[r][c] ** 2 for r in range(3))) for c in range(3)]


def unscaled(basis):
    s = [v or 1.0 for v in col_scale(basis)]
    return [[basis[r][c] / s[c] for c in range(3)] for r in range(3)]


def scaled(basis, s):
    return [[basis[r][c] * s[c] for c in range(3)] for r in range(3)]


def euler_basis(deg):
    """Basis.from_euler of degrees (x, y, z), in Godot's default YXZ order: Ry * Rx * Rz."""
    x, y, z = (math.radians(float(v)) for v in deg)
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    rx = [[1, 0, 0], [0, cx, -sx], [0, sx, cx]]
    ry = [[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]
    rz = [[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]
    return mat_mul(ry, mat_mul(rx, rz))


def color_value(text):
    h = str(text).lstrip("#")
    if not re.fullmatch(r"[0-9a-fA-F]{6}([0-9a-fA-F]{2})?", h):
        raise ValueError(f"{text!r} is no #rrggbb colour")
    parts = [int(h[i:i + 2], 16) / 255.0 for i in range(0, len(h), 2)]
    if len(parts) == 3:
        parts.append(1.0)
    return "Color(" + ", ".join(num(round(p, 4)) for p in parts) + ")"


# --- sections

def _scan(line, depth, quote):
    """The bracket depth and the open-string state after a line of a value."""
    i = 0
    while i < len(line):
        c = line[i]
        if quote:
            if c == "\\":
                i += 1
            elif c == '"':
                quote = False
        elif c == '"':
            quote = True
        elif c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
        i += 1
    return max(depth, 0), quote


class Section:
    def __init__(self, header):
        self.header = header  # the line, or None for what stands before the first header
        self.body = []  # the lines under it, trailing blank lines too
        self._parse()

    def _parse(self):
        m = HEADER_RE.match(self.header or "")
        self.kind = m.group(1) if m else ""
        self.attrs = {k: v for k, v in ATTR_RE.findall(m.group(2))} if m else {}

    def attr(self, name, default=None):
        v = self.attrs.get(name)
        if v is None:
            return default
        return v[1:-1] if v.startswith('"') else v

    def set_attr(self, name, value):
        """Rewrites one attribute's value in the header line; the rest of the line keeps its bytes."""
        m = re.search(r"(\s" + re.escape(name) + r"=)(" + VALUE + ")", self.header)
        if m:
            self.header = self.header[:m.start(2)] + value + self.header[m.end(2):]
        else:
            end = self.header.rindex("]")
            self.header = self.header[:end] + f" {name}={value}" + self.header[end:]
        self._parse()

    def props(self):
        """[(name, first line, one past its last line)] of the body."""
        out = []
        i = 0
        while i < len(self.body):
            m = PROP_RE.match(self.body[i])
            if not m:
                i += 1
                continue
            depth, quote = _scan(m.group(2), 0, False)
            j = i + 1
            while (depth > 0 or quote) and j < len(self.body):
                depth, quote = _scan(self.body[j], depth, quote)
                j += 1
            out.append((m.group(1), i, j))
            i = j
        return out

    def get(self, name):
        for prop, i, j in self.props():
            if prop == name:
                return "\n".join([PROP_RE.match(self.body[i]).group(2)] + self.body[i + 1:j])
        return None

    def has(self, name):
        return any(prop == name for prop, _i, _j in self.props())

    def set(self, name, value):
        line = f"{name} = {value}"
        props = self.props()
        for prop, i, j in props:
            if prop == name:
                self.body[i:j] = [line]
                return
        at = props[-1][2] if props else 0
        self.body.insert(at, line)

    def remove(self, name):
        for prop, i, j in self.props():
            if prop == name:
                del self.body[i:j]
                return True
        return False

    def lines(self):
        return ([self.header] if self.header is not None else []) + self.body


class Scene:
    def __init__(self, text):
        self.eol = "\r\n" if "\r\n" in text else "\n"
        self.final_newline = text.endswith("\n")
        lines = text.replace("\r\n", "\n").split("\n")
        if self.final_newline:
            lines.pop()
        self.sections = [Section(None)]
        depth, quote = 0, False
        for line in lines:
            if depth == 0 and not quote and line.startswith("[") and HEADER_RE.match(line):
                self.sections.append(Section(line))
                continue
            self.sections[-1].body.append(line)
            depth, quote = _scan(line, depth, quote)
        self._paths = None

    def dump(self):
        lines = [line for s in self.sections for line in s.lines()]
        return self.eol.join(lines) + (self.eol if self.final_newline else "")

    # --- nodes

    def nodes(self):
        """{path: Section} in file order. The root is "."."""
        if self._paths is None:
            self._paths = {}
            for s in self.sections:
                if s.kind != "node":
                    continue
                parent = s.attr("parent")
                path = "." if parent is None else s.attr("name") if parent == "." else f"{parent}/{s.attr('name')}"
                self._paths.setdefault(path, s)
        return self._paths

    def node(self, path):
        return self.nodes().get(path or ".")

    def path_of(self, section):
        return next((p for p, s in self.nodes().items() if s is section), None)

    def root_name(self):
        root = self.node(".")
        return root.attr("name", "") if root else ""

    def is_baked(self):
        """A builder's bake wrote this scene: its nodes carry metadata/src with the call site."""
        return any(s.kind == "node" and s.has("metadata/src") for s in self.sections)

    def local(self, section):
        xf = parse_transform(section.get("transform") or "")
        if xf is not None:
            return xf
        pos = parse_vector(section.get("position") or "")
        return (IDENTITY[0], pos) if pos else IDENTITY

    def parent_world(self, path):
        """The world transform of a node path's parent, or None when a parent is not in this file."""
        if path == ".":
            return IDENTITY
        parent = path.rpartition("/")[0] or "."
        return self.world(parent)

    def world(self, path):
        section = self.node(path)
        if section is None:
            return None
        up = self.parent_world(path)
        return None if up is None else xf_mul(up, self.local(section))

    @staticmethod
    def is_control(section):
        return any(section.has(p) for p in ("layout_mode", "anchors_preset", "offset_left", "offset_top", "offset_right", "offset_bottom"))

    def is_flat(self, section):
        """A Node2D or a Control, as far as the file says: a Vector2 position, or a Control's layout properties."""
        return self.is_control(section) or parse_vector2(section.get("position") or "") is not None

    def world2(self, path):
        """Where a Node2D or a Control stands on the canvas, [x, y]: its own position plus its parents'. None when a
        parent is not in this file. A parent's rotation and scale, and a Control's anchors, are not followed."""
        section = self.node(path)
        if section is None:
            return None
        if path == ".":
            up = [0.0, 0.0]
        else:
            up = self.world2(path.rpartition("/")[0] or ".")
            if up is None:
                return None
        if self.is_control(section):
            own = [float(section.get("offset_left") or 0.0), float(section.get("offset_top") or 0.0)]
        else:
            own = parse_vector2(section.get("position") or "") or [0.0, 0.0]
        return [up[0] + own[0], up[1] + own[1]]

    def set_world(self, section, pos=None, rot_deg=None, scale=None):
        """Writes the node's local transform so that it stands at a world position / rotation, with a local scale.
        What is not given stays. Returns the property written, or raises ValueError."""
        path = self.path_of(section)
        up = self.parent_world(path)
        if up is None:
            raise ValueError("a parent of this node is inside an instanced scene: promote it in that scene's file")
        local = self.local(section)
        basis, origin = [list(r) for r in local[0]], list(local[1])
        if rot_deg is not None or scale is not None:
            size = [float(v) for v in scale] if scale is not None else col_scale(basis)
            turn = mat_mul(mat_inv(unscaled(up[0])), euler_basis(rot_deg)) if rot_deg is not None else unscaled(basis)
            basis = scaled(turn, size)
        if pos is not None:
            inv = xf_inv(up)
            origin = [a + b for a, b in zip(mat_vec(inv[0], [float(v) for v in pos]), inv[1])]
        if not section.has("transform") and section.has("position") and rot_deg is None and scale is None:
            section.set("position", "Vector3(" + ", ".join(num(v) for v in origin) + ")")
            return "position"
        for stale in ("position", "rotation", "rotation_degrees", "scale"):
            section.remove(stale)  # `transform` holds all of them
        section.set("transform", fmt_transform((basis, origin)))
        return "transform"

    # --- resources and new nodes

    def ext_resources(self):
        return [s for s in self.sections if s.kind == "ext_resource"]

    def ext_path(self, ident):
        for s in self.ext_resources():
            if s.attr("id") == ident:
                return s.attr("path", "")
        return ""

    def instance_path(self, section):
        m = re.match(r'ExtResource\("([^"]*)"\)', section.attrs.get("instance", ""))
        return self.ext_path(m.group(1)) if m else ""

    def add_ext_resource(self, kind, path, uid=None):
        """The id of an ext_resource for `path`: the one the scene has, or a new line after the last one."""
        for s in self.ext_resources():
            if s.attr("path") == path:
                return s.attr("id")
        taken = {s.attr("id") for s in self.ext_resources()}
        n = len(taken) + 1
        k = 1
        while f"{n}_hw{k}" in taken:
            k += 1
        ident = f"{n}_hw{k}"
        uid_part = f' uid="{uid}"' if uid else ""
        new = Section(f'[ext_resource type="{kind}"{uid_part} path="{path}" id="{ident}"]')
        last = max((i for i, s in enumerate(self.sections) if s.kind == "ext_resource"), default=None)
        if last is not None:
            tail = self.sections[last].body  # the blank lines after the block of ext_resource lines
            keep = len(tail)
            while keep > 0 and tail[keep - 1] == "":
                keep -= 1
            new.body = tail[keep:]
            del tail[keep:]
            self.sections.insert(last + 1, new)
        else:
            first = next((i for i, s in enumerate(self.sections) if s.kind == "gd_scene"), 0)
            if not self.sections[first].body or self.sections[first].body[-1] != "":
                self.sections[first].body.append("")
            new.body = [""]
            self.sections.insert(first + 1, new)
        head = next((s for s in self.sections if s.kind == "gd_scene"), None)
        if head is not None and head.attr("load_steps") is not None:
            head.set_attr("load_steps", str(int(head.attr("load_steps")) + 1))
        return ident

    def free_name(self, parent, want):
        names = {s.attr("name") for s in self.sections if s.kind == "node" and s.attr("parent") == parent}
        want = re.sub(r'[.:@/"%]', "_", want) or "Node"
        name, n = want, 2
        while name in names:
            name, n = f"{want}{n}", n + 1
        return name

    def add_node(self, name, kind, parent, props, instance=None):
        """A new node section before the first [connection] / [editable], or at the end. Returns it."""
        header = f'[node name="{name}"' + (f' type="{kind}"' if kind else "") + f' parent="{parent}"'
        header += f' instance=ExtResource("{instance}")]' if instance else "]"
        new = Section(header)
        new.body = list(props)
        at = next((i for i, s in enumerate(self.sections) if s.kind in ("connection", "editable")), len(self.sections))
        before = self.sections[at - 1]
        if at == len(self.sections):
            if before.lines() and before.lines()[-1] != "":
                before.body.append("")
        else:
            new.body.append("")
            if before.lines() and before.lines()[-1] != "":
                before.body.append("")
        self.sections.insert(at, new)
        self._paths = None
        return new

    def remove_node(self, section):
        """Takes a node section out of the scene, with every node under its path and every [connection] and
        [editable] line that names one of them. Returns (paths removed, connections removed). Every other line stays
        as it was read; a resource only this node used stays too (Godot drops it at its next save)."""
        path = self.path_of(section)
        if path is None:
            raise ValueError("the node is not in this scene")
        if path == ".":
            raise ValueError("the scene's root cannot be deleted")
        paths = self.nodes()
        gone = [p for p in paths if p == path or p.startswith(path + "/")]
        dead = {id(paths[p]) for p in gone}
        links = 0
        for s in self.sections:
            if s.kind == "connection" and any(s.attr(end) in gone for end in ("from", "to")):
                dead.add(id(s))
                links += 1
            elif s.kind == "editable" and s.attr("path") in gone:
                dead.add(id(s))
        self.sections = [s for s in self.sections if id(s) not in dead]
        self._paths = None
        return gone, links

    def add_sub_resource(self, kind, props):
        """A new [sub_resource] section after the last one (else after the ext_resources, else after the header).
        Returns its id."""
        taken = {s.attr("id") for s in self.sections if s.kind == "sub_resource"}
        n = 1
        while f"{kind}_hw{n}" in taken:
            n += 1
        ident = f"{kind}_hw{n}"
        new = Section(f'[sub_resource type="{kind}" id="{ident}"]')
        new.body = list(props) + [""]
        at = max((i for i, s in enumerate(self.sections) if s.kind in ("sub_resource", "ext_resource", "gd_scene")), default=0)
        before = self.sections[at]
        if before.lines() and before.lines()[-1] != "":
            before.body.append("")
        self.sections.insert(at + 1, new)
        head = next((s for s in self.sections if s.kind == "gd_scene"), None)
        if head is not None and head.attr("load_steps") is not None:
            head.set_attr("load_steps", str(int(head.attr("load_steps")) + 1))
        return ident

    def script_exports(self, section, repo):
        """The names a node's own script exports (@export var <name>), read from the script's text; empty when the
        node has no script line or the file cannot be read."""
        m = re.match(r'ExtResource\("([^"]*)"\)', section.get("script") or "")
        path = self.ext_path(m.group(1)) if m else ""
        if not path.startswith("res://") or not repo:
            return set()
        try:
            with open(os.path.join(repo, path[6:]), encoding="utf-8") as f:
                return set(EXPORT_RE.findall(f.read()))
        except OSError:
            return set()

    def default_parent(self, cat, want=None):
        if want:
            if self.node(want) is None:
                raise ValueError(f"no node {want!r} in the scene to parent the new node to")
            return want
        for name in PARENTS.get(cat, ()):
            for path in self.nodes():
                if path.rpartition("/")[2] == name:
                    return path
        return "."


# --- keys

def split_key(key):
    """(id, [x, y, z] or None, twin number) of "scope:cat:id@x,y,z~n#i"."""
    base = key.split("#")[0]
    head, at, tail = base.rpartition("@")
    if not at:
        return (base.split(":")[-1], None, 1)
    coords, _, twin = tail.partition("~")
    try:
        pos = [float(p) for p in coords.split(",")]
    except ValueError:
        pos = []
    return (head.split(":")[-1], pos if len(pos) == 3 else None, int(twin) if twin.isdigit() else 1)


CANVAS_CATS = ("sprite2d", "ui", "light2d", "tile2d", "prop2d", "canvas2d")  # the categories a Node2D or a Control gets


def find_by_key(scene, key, pin_path="", flat=None):
    """The node section a patch key names, or None. By the world position in the key (then the id, where two nodes
    stand on one spot), else by a pin's node path. A Node2D or a Control is matched only by a canvas key (`flat`:
    the entry's values are 2D; left out, the key's category says): a 3D key at (0, 0, 0) is not the window's
    background. A pin's path names a node of this file, or one inside a scene this file instances (then that
    instance is the answer); a node the game added at run time under a node of this file is in no file: None."""
    ident, pos, twin = split_key(key)
    if flat is None:
        flat = key.split("#")[0].rpartition("@")[0].rpartition(":")[0].split(":")[-1] in CANVAS_CATS
    if pos is not None and "#" not in key:
        near = []
        for path, section in scene.nodes().items():
            if path == ".":
                continue
            world = scene.world(path) if not scene.is_flat(section) else None  # a Control has no 3D place: it is not "at the origin"
            if world is not None and all(abs(world[1][i] - pos[i]) <= POS_TOLERANCE for i in range(3)):
                near.append((path, section))
            elif flat and pos[2] == 0.0 and scene.is_flat(section):  # a canvas key: (x, y, 0) of a Node2D or a Control
                flat = scene.world2(path)
                if flat is not None and all(abs(flat[i] - pos[i]) <= POS_TOLERANCE for i in range(2)):
                    near.append((path, section))
        if len(near) > 1:
            def named(item):
                path, section = item
                asset = os.path.splitext(os.path.basename(scene.instance_path(section)))[0].split("__")[0]
                return ident.lower() in (path.rpartition("/")[2].lower(), asset.lower())
            near = [item for item in near if named(item)] or near
            # a group and the one thing in it stand on one spot: the innermost is the thing
            near = [item for item in near if not any(o[0].startswith(item[0] + "/") for o in near)] or near
        if near:
            return near[min(twin, len(near)) - 1][1]
    if pin_path:
        parts = pin_path.strip("/").split("/")
        root = scene.root_name()
        if root in parts:
            rest = parts[parts.index(root) + 1:]
            whole = len(rest)
            while rest:
                section = scene.node("/".join(rest))
                if section is not None:
                    return section if len(rest) == whole or "instance" in section.attrs else None
                rest.pop()
    return None


def find_uid(repo, asset):
    """The uid of a res:// asset without Godot: its .import file, or a text scene's or resource's header."""
    if not repo or not asset.startswith("res://"):
        return None
    path = os.path.join(repo, asset[len("res://"):])
    for candidate, pattern in ((path + ".import", r'^uid="(uid://[^"]+)"'), (path, r'^\[gd_(?:scene|resource)[^\]]*\buid="(uid://[^"]+)"')):
        if candidate == path and not path.endswith((".tscn", ".tres")):
            continue
        try:
            with open(candidate, encoding="utf-8") as f:
                for _ in range(12):
                    m = re.match(pattern, f.readline())
                    if m:
                        return m.group(1)
        except OSError:
            pass
    return None


# --- one scene's patch as edits

def light_kind(section):
    return {"OmniLight3D": "omni", "SpotLight3D": "spot"}.get(section.attr("type", ""), "")


FLICKER = ("flicker", "flicker_hz", "flicker_style")
SPRITES_3D = ("Sprite3D", "AnimatedSprite3D", "Label3D")


def flicker_props(fields):
    """A light's flicker fields as metadata lines: the running overlay drives a light that carries them, and a game
    that ships the effect reads the same three."""
    out = []
    for field in FLICKER:
        if fields.get(field) is not None:
            out.append((f"metadata/handwave_{field}", f'"{fields[field]}"' if field == "flicker_style" else real(fields[field])))
    return out


def variant(value):
    """A JSON value as Godot writes it in a .tscn: a string quoted, true / false, a number, a Dictionary, an Array."""
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return num(value) if isinstance(value, int) else real(value)
    if isinstance(value, dict):
        return "{" + ", ".join(f"{json.dumps(str(k))}: {variant(v)}" for k, v in value.items()) + "}"
    if isinstance(value, list):
        return "[" + ", ".join(variant(v) for v in value) + "]"
    return json.dumps("" if value is None else str(value), ensure_ascii=False)


def wire_props(scene, section, fields, repo, say, where):
    """A node's `behaviors` and `waypoints` as metadata lines; a behaviour field the node's own script exports is
    written as that property too. Metadata never breaks a scene: a node with no script for it just carries it."""
    behaviors, waypoints = fields.get("behaviors"), fields.get("waypoints")
    if "behaviors" in fields:
        if behaviors:
            section.set(BEHAVIOR_META, variant(behaviors))
            say(f"      SET   {where}: {BEHAVIOR_META} = {variant(behaviors)}")
            for name in sorted(scene.script_exports(section, repo) & set(behaviors)):
                section.set(name, variant(behaviors[name]))
                say(f"      SET   {where}: {name} = {variant(behaviors[name])}   (its script exports it)")
        elif section.remove(BEHAVIOR_META):
            say(f"      SET   {where}: {BEHAVIOR_META} removed")
    if "waypoints" in fields:
        if waypoints:
            value = "[" + ", ".join("Vector3(" + ", ".join(num(v) for v in p) + ")" for p in waypoints) + "]"
            section.set(WAYPOINT_META, value)
            say(f"      SET   {where}: {WAYPOINT_META} = {len(waypoints)} point{'' if len(waypoints) == 1 else 's'} (world)")
        elif section.remove(WAYPOINT_META):
            say(f"      SET   {where}: {WAYPOINT_META} removed")


def flat_fields(fields):
    """The entry is a Node2D's or a Control's: pos [x, y], rot_deg a number, or scale [sx, sy]."""
    pos, rot, sc = fields.get("pos"), fields.get("rot_deg"), fields.get("scale")
    return (isinstance(pos, list) and len(pos) == 2) or isinstance(rot, (int, float)) or (isinstance(sc, list) and len(sc) == 2)


def apply_set_2d(scene, section, fields, say):
    """One `set` entry onto a Node2D or a Control. Its position moves by what the patch moved it from where the file
    has it, so a parent's offset and a Control's anchors keep working; rotation and scale are written whole."""
    left = []
    where = scene.path_of(section)
    pos, rot, sc = fields.get("pos"), fields.get("rot_deg"), fields.get("scale")
    if pos is not None:
        at = scene.world2(where)
        if at is None or not isinstance(pos, list) or len(pos) < 2:
            say(f"      SKIP  {where}: pos needs [x, y] and a parent chain in this file")
            left.append("pos")
        else:
            dx, dy = float(pos[0]) - at[0], float(pos[1]) - at[1]
            if scene.is_control(section):
                for name, by in (("offset_left", dx), ("offset_top", dy), ("offset_right", dx), ("offset_bottom", dy)):
                    section.set(name, real(float(section.get(name) or 0.0) + by))
                say(f"      SET   {where}: offsets moved by ({num(dx)}, {num(dy)})")
            else:
                old = parse_vector2(section.get("position") or "") or [0.0, 0.0]
                section.set("position", f"Vector2({num(old[0] + dx)}, {num(old[1] + dy)})")
                say(f"      SET   {where}: position = {section.get('position')}")
    if rot is not None:
        if isinstance(rot, list):
            say(f"      SKIP  {where}: rot_deg is one number for a 2D or UI node")
            left.append("rot_deg")
        else:
            section.set("rotation", real(math.radians(float(rot))))
            say(f"      SET   {where}: rotation = {section.get('rotation')}")
    if sc is not None:
        sx, sy = (float(sc[0]), float(sc[1])) if isinstance(sc, list) else (float(sc), float(sc))
        section.set("scale", f"Vector2({num(sx)}, {num(sy)})")
        say(f"      SET   {where}: scale = {section.get('scale')}")
    if fields.get("hidden") is True:
        section.set("visible", "false")
        say(f"      SET   {where}: visible = false")
    elif fields.get("hidden") is False and section.remove("visible"):
        say(f"      SET   {where}: visible line removed (shown is the default)")
    if fields.get("modulate") is not None:
        section.set("modulate", color_value(fields["modulate"]))
        say(f"      SET   {where}: modulate = {section.get('modulate')}")
    for field in ("energy", "range", "attenuation", "color", "shadow") + FLICKER:
        if fields.get(field) is not None:
            say(f"      SKIP  {where}: {field} is a 3D light's")
            left.append(field)
    return left


def apply_set(scene, section, fields, say, repo=""):
    """One `set` entry onto a node section. Says what it wrote; returns the fields it could not write."""
    wire_props(scene, section, fields, repo, say, scene.path_of(section))
    if flat_fields(fields) or scene.is_flat(section):
        return apply_set_2d(scene, section, fields, say)
    left = []
    where = scene.path_of(section)
    if any(fields.get(k) is not None for k in ("pos", "rot_deg", "scale")):
        sc = fields.get("scale")
        if sc is not None and not isinstance(sc, list):
            sc = [float(sc)] * 3
        try:
            prop = scene.set_world(section, fields.get("pos"), fields.get("rot_deg"), sc)
            say(f"      SET   {where}: {prop} = {section.get(prop)}")
        except ValueError as e:
            say(f"      SKIP  {where}: {e}")
            left += [k for k in ("pos", "rot_deg", "scale") if fields.get(k) is not None]
    if fields.get("hidden") is True:
        section.set("visible", "false")
        say(f"      SET   {where}: visible = false")
    elif fields.get("hidden") is False and section.remove("visible"):
        say(f"      SET   {where}: visible line removed (shown is the default)")
    kind = light_kind(section)
    for field in ("energy", "range", "attenuation", "color", "shadow"):
        if fields.get(field) is None:
            continue
        if field in ("range", "attenuation"):
            if not kind:
                say(f"      SKIP  {where}: {field} is for an OmniLight3D or a SpotLight3D, this is {section.attr('type', 'an instance')}")
                left.append(field)
                continue
            prop, value = f"{kind}_{field}", real(fields[field])
        elif not section.attr("type", "").endswith("Light3D"):
            say(f"      SKIP  {where}: {field} is a light's, this is {section.attr('type', 'an instance')}")
            left.append(field)
            continue
        elif field == "energy":
            prop, value = "light_energy", real(fields[field])
        elif field == "color":
            prop, value = "light_color", color_value(fields[field])
        else:
            prop, value = "shadow_enabled", "true" if fields[field] else "false"
        section.set(prop, value)
        say(f"      SET   {where}: {prop} = {value}")
    if any(fields.get(f) is not None for f in FLICKER):
        if section.attr("type", "").endswith("Light3D"):
            for prop, value in flicker_props(fields):
                section.set(prop, value)
                say(f"      SET   {where}: {prop} = {value}")
        else:
            say(f"      SKIP  {where}: flicker is a light's, this is {section.attr('type', 'an instance')}")
            left += [f for f in FLICKER if fields.get(f) is not None]
    if fields.get("solid") is not None and not solid_entry(scene, section, fields, say):
        left += [k for k in ("solid", "solid_box") if fields.get(k) is not None]
    if fields.get("modulate") is not None:
        if section.attr("type", "") in SPRITES_3D:
            section.set("modulate", color_value(fields["modulate"]))
            say(f"      SET   {where}: modulate = {section.get('modulate')}")
        else:
            say(f"      SKIP  {where}: modulate is a sprite's, a Node2D's or a Control's, this is {section.attr('type', 'an instance')}")
            left.append("modulate")
    return left


SOLID_NODE = "Collider"  # the StaticBody3D `solid: true` is baked as


def solid_entry(scene, section, fields, say):
    """`solid` onto a node section. true: a StaticBody3D child named Collider with one CollisionShape3D, a BoxShape3D
    the size of `solid_box` (the box of the node's meshes in its own space, which the game measures). false: the
    CollisionShape3D nodes under it in this file get `disabled = true`. Returns False when it could not be written."""
    where = scene.path_of(section)
    parent = "." if where == "." else where
    under = [(p, s) for p, s in scene.nodes().items() if p.startswith(("" if where == "." else where + "/")) and p != where]
    if fields.get("solid") is True:
        if any(s.attr("type") in ("StaticBody3D", "CollisionShape3D", "CharacterBody3D", "RigidBody3D", "AnimatableBody3D") for _p, s in under):
            for path, s in under:
                if s.attr("type") == "CollisionShape3D" and s.remove("disabled"):
                    say(f"      SET   {path}: disabled line removed (the shape is on)")
            say(f"      NOTE  {where} has a collider of its own in this file: no second one is written")
            return True
        box = fields.get("solid_box")
        if not (isinstance(box, list) and len(box) == 6):
            say(f"      SKIP  {where}: solid has no solid_box (it was set from the command line, so nothing measured the prop). Turn Solid on "
                "on the node's card in the game, or pass solid_box=cx,cy,cz,sx,sy,sz (the box's middle and size in the node's own space)")
            return False
        res = scene.add_sub_resource("BoxShape3D", ["size = Vector3(" + ", ".join(num(max(float(v), 0.02)) for v in box[3:]) + ")"])
        body = scene.add_node(scene.free_name(parent, SOLID_NODE), "StaticBody3D", parent, [])
        mid = [float(v) for v in box[:3]]
        lift = [f"transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {num(mid[0])}, {num(mid[1])}, {num(mid[2])})"] if any(abs(v) > 0.0005 for v in mid) else []
        scene.add_node("Shape", "CollisionShape3D", scene.path_of(body), lift + [f'shape = SubResource("{res}")'])
        say(f"      ADD   {scene.path_of(body)}   (StaticBody3D + CollisionShape3D, BoxShape3D {', '.join(num(v) for v in box[3:])})")
        return True
    shapes = [(p, s) for p, s in under if s.attr("type") == "CollisionShape3D"]
    if not shapes:
        say(f"      SKIP  {where}: solid=false, and no CollisionShape3D of it is in this file (an instanced scene keeps its own: "
            "turn it off in that scene, or make the instance's children editable)")
        return False
    for path, s in shapes:
        s.set("disabled", "true")
        say(f"      SET   {path}: disabled = true")
    return True


def add_entry(scene, entry, repo, parent, say):
    """One `add` entry as a new node section (and its ext_resource). Returns the node's path."""
    cat = entry.get("cat", "light")
    under = scene.default_parent(cat, parent)
    up = scene.world(under)
    if up is None:
        raise ValueError(f"the parent {under!r} is inside an instanced scene")
    sc = entry.get("scale", [1.0, 1.0, 1.0])
    sc = [float(v) for v in sc] if isinstance(sc, list) else [float(sc)] * 3
    basis = scaled(mat_mul(mat_inv(unscaled(up[0])), euler_basis(entry.get("rot_deg", [0, 0, 0]))), sc)
    inv = xf_inv(up)
    origin = [a + b for a, b in zip(mat_vec(inv[0], [float(v) for v in entry.get("pos", [0, 0, 0])]), inv[1])]
    props = [f"transform = {fmt_transform((basis, origin))}"]
    ident = str(entry.get("id", "new"))
    if cat == "light":
        kind = "spot" if entry.get("type") == "spot" else "omni"
        name = scene.free_name(under, str(entry.get("name") or f"Light_{ident}"))
        props.append(f"light_color = {color_value(entry.get('color', '#ffffff'))}")
        props.append(f"light_energy = {real(entry.get('energy', 1.0))}")
        if entry.get("shadow"):
            props.append("shadow_enabled = true")
        props.append(f"{kind}_range = {real(entry.get('range', 5.0))}")
        props.append(f"{kind}_attenuation = {real(entry.get('attenuation', 1.0))}")
        if float(entry.get("flicker") or 0.0) > 0.0:
            props += [f"{prop} = {value}" for prop, value in flicker_props(entry)]
        node = scene.add_node(name, "SpotLight3D" if kind == "spot" else "OmniLight3D", under, props)
    elif cat == "zone":
        shape = str(entry.get("zone", "box"))
        name = scene.free_name(under, str(entry.get("name") or (entry.get("behaviors") or {}).get("id") or f"Zone_{ident}"))
        if shape == "point":
            node = scene.add_node(name, "Marker3D", under, props)
        else:
            if shape == "sphere":
                res = scene.add_sub_resource("SphereShape3D", [f"radius = {real(entry.get('radius', 1.0))}"])
                lift = 0.0
            else:
                size = [float(v) for v in entry.get("zone_size", [2.0, 2.0, 2.0])]
                res = scene.add_sub_resource("BoxShape3D", ["size = Vector3(" + ", ".join(num(v) for v in size) + ")"])
                lift = size[1] * 0.5  # the box stands on the zone's pos, as it does in the game
            node = scene.add_node(name, "Area3D", under, props)
            where = scene.path_of(node)
            shape_props = ([f"transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, {num(lift)}, 0)"] if lift else []) + [f'shape = SubResource("{res}")']
            scene.add_node("Shape", "CollisionShape3D", where, shape_props)
    else:
        asset = str(entry.get("asset", ""))
        ext = os.path.splitext(asset)[1].lower()
        if not asset.startswith("res://") or ext not in TYPES:
            raise ValueError(f"add {ident}: {asset!r} is no res:// scene, model or texture"
                             + (" (an actor with no asset comes from the adapter's catalog: pass asset=res://...)" if cat == "actor" else ""))
        res = scene.add_ext_resource(TYPES[ext], asset, find_uid(repo, asset))
        base = os.path.splitext(os.path.basename(asset))[0]
        name = scene.free_name(under, str(entry.get("name") or entry.get("actor_id") or base))
        if TYPES[ext] == "Texture2D":  # a sprite figure: a billboard that faces the camera about y
            props += ["billboard = 2", f'texture = ExtResource("{res}")']
            node = scene.add_node(name, "Sprite3D", under, props)
            say("      NOTE  a sprite figure is written as a plain Sprite3D: give it the game's own actor scene or script")
        else:
            node = scene.add_node(name, None, under, props, instance=res)
        if entry.get("ground"):
            say(f"      NOTE  ground: true: y = {num(entry.get('pos', [0, 0, 0])[1])} is the floor under the foot. The game lifts the mesh "
                "onto it at run time; a scene file holds the origin, so check the height after a reload")
    where = scene.path_of(node)
    say(f"      ADD   {where}" + (f"   ({entry.get('asset')})" if entry.get("asset") else f"   ({entry.get('zone')} zone)" if cat == "zone" else ""))
    wire_props(scene, node, entry, repo, say, where)
    if cat == "prop" and entry.get("solid") is True:
        solid_entry(scene, node, entry, say)
    return where


def swap_entry(scene, section, asset, repo, say):
    ext = os.path.splitext(asset)[1].lower()
    if "instance" not in section.attrs:
        raise ValueError("the node is no scene instance: there is no asset to swap")
    if TYPES.get(ext) != "PackedScene" or not asset.startswith("res://"):
        raise ValueError(f"{asset!r} is no res:// scene or model")
    was = scene.instance_path(section)
    res = scene.add_ext_resource("PackedScene", asset, find_uid(repo, asset))
    section.set_attr("instance", f'ExtResource("{res}")')
    scene._paths = None
    say(f"      SWAP  {scene.path_of(section)}: {was or '?'} -> {asset}")
    say("      NOTE  the live stand-in was fitted to the old prop's height: set the scale to match and look at a capture")


def env_entry(scene, env, say):
    """ambient_energy onto the scene's Environment sub_resource, sun_energy onto its first DirectionalLight3D.
    Returns the fields it found no place for."""
    left = []
    for field, value in env.items():
        if field == "ambient_energy":
            target = next((s for s in scene.sections if s.kind == "sub_resource" and s.attr("type") == "Environment"), None)
            if target is None:
                left.append(field)
                continue
            target.set("ambient_light_energy", real(value))
            say(f"      ENV   Environment {target.attr('id')}: ambient_light_energy = {real(value)}")
        elif field == "sun_energy":
            target = next((s for s in scene.sections if s.kind == "node" and s.attr("type") == "DirectionalLight3D"), None)
            if target is None:
                left.append(field)
                continue
            target.set("light_energy", real(value))
            say(f"      ENV   {scene.path_of(target)}: light_energy = {real(value)}")
        else:
            left.append(field)
    return left


def promote_section(scene, sec, repo="", pin_paths=None, parent=None, say=print):
    """Writes what it can of one scene's patch section into the Scene. Returns what is left for another path, in
    the section's own shape: {"set": {key: fields}, "add": [entries], "swap": {key: asset}, "env": {field: value}}.
    A node a builder baked (it has metadata/src) is left: its builder is its source."""
    pin_paths = pin_paths or {}
    left = {"set": {}, "add": [], "swap": {}, "env": {}}
    baked = scene.is_baked()
    # every key is looked up before the first edit: a key is the place the node had, and a `set` moves it
    found = {key: find_by_key(scene, key, pin_paths.get(key, ""), True if flat_fields((sec.get("set") or {}).get(key) or {}) else None)
             for key in list(sec.get("set") or {}) + list(sec.get("swap") or {})}
    deletes = []
    for key, fields in (sec.get("set") or {}).items():
        node = found[key]
        if node is None or node.has("metadata/src") or "#" in key:  # one piece of a batch is in its MultiMesh's buffer, not in a line of text
            left["set"][key] = fields
            continue
        if fields.get("delete") is True:  # after every other edit: a key is looked up by where its node stands
            deletes.append((key, node))
            continue
        fields = {k: v for k, v in fields.items() if k not in ("delete", "src")}
        say(f"  SET {key}")
        rest = apply_set(scene, node, fields, say, repo)
        if fields.get("note"):
            say(f"      note  {fields['note']}")
        if rest:
            left["set"][key] = {k: fields[k] for k in rest}
    for entry in sec.get("add") or []:
        if baked:
            left["add"].append(entry)
            continue
        say(f"  ADD {entry.get('id', '?')} {entry.get('cat', 'light')}")
        try:
            add_entry(scene, entry, repo, parent, say)
        except ValueError as e:
            say(f"      SKIP  {e}")
            left["add"].append(entry)
    for key, asset in (sec.get("swap") or {}).items():
        node = found[key]
        if node is None or node.has("metadata/src"):
            left["swap"][key] = asset
            continue
        say(f"  SWAP {key}")
        try:
            swap_entry(scene, node, str(asset), repo, say)
        except ValueError as e:
            say(f"      SKIP  {e}")
            left["swap"][key] = asset
    for key, node in deletes:
        say(f"  DELETE {key}")
        if scene.path_of(node) is None:
            say("      NOTE  already gone: it stood under a node deleted above")
            continue
        try:
            gone, links = scene.remove_node(node)
        except ValueError as e:
            say(f"      SKIP  {e}")
            left["set"][key] = sec["set"][key]
            continue
        say(f"      DELETE node {gone[0]}" + (f"   (and {len(gone) - 1} under it: {', '.join(gone[1:4])}{', ...' if len(gone) > 4 else ''})" if len(gone) > 1 else ""))
        if links:
            say(f"      DELETE {links} [connection] line{'' if links == 1 else 's'} to or from it")
    env = sec.get("env") or {}
    if env and not baked:
        say("  ENV")
        left["env"] = {k: env[k] for k in env_entry(scene, env, say)}
    else:
        left["env"] = dict(env)
    return left


def write_atomic(path, text):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="") as f:
        f.write(text)
    os.replace(tmp, path)


if __name__ == "__main__":
    print(__doc__)
