extends CanvasLayer
## Release-safe bootloader for handwave.gd.
## Holds zero preloads so stripped release builds skip addons/handwave_gd/* cleanly without parse failures.


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	const OVERLAY := "res://addons/handwave_gd/handwave_overlay.gd"
	if not ResourceLoader.exists(OVERLAY):
		queue_free()
		return
	var script := load(OVERLAY) as GDScript
	if script == null:
		queue_free()
		return
	set_script(script)
	call("_ready")
