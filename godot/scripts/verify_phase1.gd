extends SceneTree

var _inst: Node = null

func _initialize() -> void:
	print("Running Godot 4.8 Phase 1 Environment Verification...")
	MenuUI.floor_depth = 1
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	if main_scene == null:
		push_error("Failed to load main.tscn")
		quit(1)
		return
	_inst = main_scene.instantiate()
	root.add_child(_inst)
	call_deferred("_run_checks")

func _run_checks() -> void:
	var dungeon: DungeonBuilder = _inst.dungeon
	if dungeon == null:
		push_error("DungeonBuilder missing after _ready")
		quit(1)
		return

	var st := dungeon.get_stats()
	print("  [PASS] Sectors: %d | PBR Materials: %d | Blender GLB Kit: %d | Props: %d | Torches: %d | EnvDecals: %d | DreadProps: %d" % [
		st.sectors, st.materials, st.models, st.props, st.torches, st.env_decals, st.dread_props
	])
	if st.sectors != 7 or st.materials < 11 or st.models < 23 or st.props < 6 or st.torches < 4 or st.env_decals < 10 or st.dread_props < 2:
		push_error("Unexpected dungeon stats: %s" % str(st))
		quit(1)
		return

	# Verify interactive Secret Wall & Iron Portcullis
	var s_msg := dungeon.try_interact(dungeon.secret_pos)
	var g_msg := dungeon.try_interact(dungeon.gate_pos)
	if s_msg.is_empty() or not dungeon.secret_open or g_msg.is_empty() or not dungeon.gate_open:
		push_error("Interactive Secret Alcove or Iron Portcullis failed")
		quit(1)
		return
	print("  [PASS] Interactive Secret Alcove & Iron Portcullis verified")

	print("ALL GODOT PHASE 1 CHECKS PASSED.")
	quit(0)
