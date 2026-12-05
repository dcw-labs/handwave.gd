extends RefCounted
## The shelf's asset tags: lowercase words an asset can be found and filtered by. Three sources, in this order:
## the person's own (asset_tags.json in the out folder: {"res://...": ["tavern", "hero_prop"]}, edited on a shelf row
## or with `handwave.py tags`), the adapter's (HandwaveAdapter.get_asset_tags), and the words of the asset's path.

const Pins := preload("res://addons/handwave_gd/handwave_pins.gd")
const Adapter := preload("res://addons/handwave_gd/handwave_adapter.gd")

const FILE := "asset_tags.json"
const MOST := 6  # inferred tags an asset gets
## Path words that say nothing about what an asset is.
const NOISE := ["res", "game", "games", "art", "arts", "asset", "assets", "model", "models", "mesh", "meshes", "scene", "scenes", "prop", "props",
		"glb", "gltf", "tscn", "scn", "obj", "fbx", "png", "src", "source", "data", "content", "resource", "resources", "misc", "common", "shared",
		"new", "old", "tmp", "temp", "test", "final", "the", "and", "lod", "low", "high", "mid", "var", "variant", "addons", "export", "exports",
		"import", "imports", "texture", "textures", "sprite", "sprites", "kit", "pack", "base", "default", "copy",
		"kb3d", "sir", "stp", "grp", "geo", "prefab", "prefabs", "lod0", "lod1", "lod2", "env", "environment", "static", "meshlib"]  # a vendor's and an exporter's own marks

var dir := ""
var custom := {}  # asset key -> Array of String
var _cache := {}  # asset key -> PackedStringArray (all three sources)


func _init(out_dir := "") -> void:
	dir = out_dir if out_dir != "" else Pins.default_dir()
	load_file()


func path() -> String:
	return dir.path_join(FILE)


func load_file() -> void:
	var got: Variant = Pins.read_json(path()).get("doc") if FileAccess.file_exists(path()) else null
	custom = {}
	_cache.clear()
	if got is Dictionary:
		for key: String in got:
			if (got as Dictionary)[key] is Array:
				custom[key] = ((got as Dictionary)[key] as Array).map(func(t: Variant) -> String: return clean(String(t))).filter(func(t: String) -> bool: return t != "")


static func clean(tag: String) -> String:
	## A tag as it is kept: lowercase, no '#', letters, digits, '_' and '-' only.
	var out := ""
	for ch: String in tag.strip_edges().to_lower().trim_prefix("#"):
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
		elif ch == " " and out != "" and not out.ends_with("_"):
			out += "_"
	return out.trim_suffix("_")


## @handwave:sensor asset_tags — an asset's tags: the person's own (asset_tags.json), the adapter's (get_asset_tags), then the words of its path (infer). of() is all three; matches() is the shelf's search ("#tag" a tag's start, a plain word a part of the name or of a tag); top() is the filter pills
static func infer(res_path: String) -> PackedStringArray:
	## The words of a path, the file's first and then its folders from the nearest out: lowercase, no digits at the
	## end, no NOISE, nothing under three letters. MOST at most.
	var out := PackedStringArray()
	var parts := res_path.trim_prefix("res://").get_basename().split("/", false)
	parts.reverse()
	for part: String in parts:
		var spaced := ""
		for i in part.length():
			var ch := part[i]
			if i > 0 and ch != ch.to_lower() and part[i - 1] != part[i - 1].to_upper():  # camelCase: a new word
				spaced += " "
			spaced += ch if (ch.to_lower() >= "a" and ch.to_lower() <= "z") or (ch >= "0" and ch <= "9") else " "
		for word: String in spaced.to_lower().split(" ", false):
			word = word.rstrip("0123456789")
			if word.length() >= 3 and not (word in NOISE) and not (word in out) and out.size() < MOST:
				out.append(word)
	return out


func of(key: String, asset := "") -> PackedStringArray:
	## Every tag of an asset, the person's own first. `key` is what asset_tags.json names it by (a prop's res:// path,
	## "actor:<id>" for an actor); `asset` is the path its words come from when the key is not a path.
	if not _cache.has(key):
		var out := PackedStringArray()
		var given: Array = custom.get(key, [])
		var from := asset if asset != "" else key
		for tag: String in given + Array(Adapter.active().get_asset_tags(from)).map(func(t: Variant) -> String: return clean(String(t))) + Array(infer(from)):
			if tag != "" and not (tag in out):
				out.append(tag)
		_cache[key] = out
	return _cache[key]


func is_custom(key: String, tag: String) -> bool:
	return tag in (custom.get(key, []) as Array)


func add(key: String, tag: String) -> bool:
	## The person's own tag on an asset, saved. False when the tag is empty or already there.
	load_file()  # the CLI may have written since
	tag = clean(tag)
	var mine: Array = custom.get(key, [])
	if tag == "" or tag in mine:
		return false
	mine.append(tag)
	custom[key] = mine
	return save() == OK


func remove(key: String, tag: String) -> bool:
	load_file()
	var mine: Array = custom.get(key, [])
	if not (tag in mine):
		return false
	mine.erase(tag)
	if mine.is_empty():
		custom.erase(key)
	else:
		custom[key] = mine
	return save() == OK


func save() -> Error:
	_cache.clear()
	return Pins.write_atomic(path(), JSON.stringify(custom, "  ", true))


static func matches(name: String, tags: PackedStringArray, query: String) -> bool:
	## Every word of the query is found: "#bar" as the start of a tag, "bar" anywhere in the name or in a tag.
	for word: String in query.to_lower().split(" ", false):
		var found := false
		if word.begins_with("#"):
			found = word == "#"
			for tag: String in tags:
				found = found or tag.begins_with(word.substr(1))
		else:
			found = word in name.to_lower()
			for tag: String in tags:
				found = found or word in tag
		if not found:
			return false
	return true


func top(keys: Array, assets: Array, most := 8) -> PackedStringArray:
	## The filter pills of a shelf: the person's own tags first, then the most frequent, `most` at most.
	var counts := {}
	var mine := {}
	for i in keys.size():
		for tag: String in of(String(keys[i]), String(assets[i])):
			counts[tag] = int(counts.get(tag, 0)) + 1
			if is_custom(String(keys[i]), tag):
				mine[tag] = true
	var names := counts.keys()
	names.sort_custom(func(a: String, b: String) -> bool:
		if mine.has(a) != mine.has(b):
			return mine.has(a)
		return int(counts[a]) > int(counts[b]) if counts[a] != counts[b] else a < b)
	return PackedStringArray(names.slice(0, most))
