@tool
extends EditorExportPlugin
## Zero release bytes: leaves handwave.gd out of an export. Every file of the addon is skipped except the boot stub
## (handwave_boot.gd, which frees itself when the overlay is not there) and plugin.cfg; so are the project's adapter
## and Handwave's output folders (either name of the setting), and res://handwave.manifest.json. A debug export keeps them only with "handwave/export/keep_in_debug" on.

## The name starts with "0_" on purpose. Godot runs export plugins sorted by name and stops at the first that takes a
## file; its own "GDScript" plugin (the .gd -> .gdc tokenizer) takes every script. A name that sorts after "GDScript"
## (plain "handwave_export_strip" does) never sees a .gd file, and the whole addon ships.
const NAME := "0_handwave_export_strip"
const ADDON := "res://addons/handwave_gd/"
const MANIFEST := "res://handwave.manifest.json"  # read by the CLI and the editor's panels; a release has no use for it
const KEEP: PackedStringArray = ["res://addons/handwave_gd/handwave_boot.gd", "res://addons/handwave_gd/plugin.cfg"]
const SIDECARS: PackedStringArray = [".uid", ".import", ".remap"]

var _is_debug := false
var _keep_in_debug := false
var _adapter_script := ""
var _output_dir := ""


func _get_name() -> String:
	return NAME


func _export_begin(_features: PackedStringArray, is_debug: bool, _path: String, _flags: int) -> void:
	_is_debug = is_debug
	_keep_in_debug = bool(ProjectSettings.get_setting("handwave/export/keep_in_debug", false))
	_adapter_script = String(ProjectSettings.get_setting("handwave/adapter/script", "")).strip_edges()
	_output_dir = output_dir()


static func output_dir() -> String:
	## The output folder the project sets, by either name of the setting (bridge.gd's resolve_dir reads the same two),
	## as a res:// path when it is relative to the project.
	for key: String in ["handwave/output/dir", "handwave/out_dir"]:
		var set_to := String(ProjectSettings.get_setting(key, "")).strip_edges()
		if set_to != "":
			return set_to if set_to.contains("://") or set_to.is_absolute_path() else "res://" + set_to.trim_prefix("./")
	return ""


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if strips(path):
		skip()


func strips(path: String) -> bool:
	## This export leaves `path` out.
	return (not _is_debug or not _keep_in_debug) and is_handwave_file(path, _adapter_script, _output_dir)


static func is_handwave_file(path: String, adapter_script := "", output_dir := "") -> bool:
	## True for a file that is Handwave's and not the game's: the addon (but not its boot stub and plugin.cfg), the
	## project's adapter (the configured script and its folder, res://handwave_adapter.gd, res://tools/handwave_*/),
	## res://handwave.manifest.json and the output folders (res://.handwave/, the configured one).
	var base := path
	for ext: String in SIDECARS:
		base = base.trim_suffix(ext)
	if base in KEEP:
		return false
	if path.begins_with(ADDON) or path.begins_with("res://tools/handwave_") or path.begins_with("res://.handwave/"):
		return true
	if base == "res://handwave_adapter.gd" or base == MANIFEST:
		return true
	if adapter_script != "":
		var folder := adapter_script.get_base_dir()
		if base == adapter_script or (folder != "res://" and path.begins_with(folder.trim_suffix("/") + "/")):
			return true
	if output_dir.begins_with("res://") and output_dir != "res://":
		return path.begins_with(output_dir.trim_suffix("/") + "/")
	return false
