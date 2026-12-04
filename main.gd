extends Node3D

## chamber controller - keys, lives, HUD, difficulty ramp and the run seed
## the loop: MOVE to stay lit and safe, but keys are sealed while you move. 
## stand still to unseal them and take one...
## and stillness is exactly what feeds the eye...!
## break the eye's sight line with a wall, or outrun its aim, to survive...

const HINT_TEXT := "MOVE: eye - solid & lit//keys sealed        STILL: keys open//eye hunts actively        R: Restart"
const KEY_HEIGHT := 0.9          
const KEY_CLEARANCE := 0.6       
const PLAYER_LAYER := 2          
const INVULN_TIME := 1.4         
const DARKNESS_RAMP := 1.6       
const MAX_DARKNESS := 0.62   
const GAZE_BAR_SIZE := Vector2(220.0, 12.0)
const SAVE_PATH := "user://observer_effect.cfg"

@export var total_keys := 4
@export var spawn_range := 6.0        
@export var min_player_dist := 2.5    
@export var min_key_spacing := 2.5    
@export var key_arm_time := 0.45      
@export var key_hover_min := 0.9      
@export var key_hover_max := 1.7      
@export var max_lives := 3
@export var fixed_seed := 0           

@onready var player: CharacterBody3D = $Player
@onready var darkness: ColorRect = $UI/DarknessOverlay
@onready var status_label: Label = $UI/StatusLabel
@onready var room_light: DirectionalLight3D = $DirectionalLight3D
@onready var eye: Node3D = get_node_or_null("eye")
@onready var sphere_emitter: Node3D = get_node_or_null("SphereEmitter")

static var run_seed := 0

var keys_collected := 0
var lives := 0
var keys_open := false
var game_ended := false
var invuln_time := 0.0
var run_time := 0.0
var best_time := 0.0

var end_layer: CanvasLayer
var end_tint: ColorRect
var end_title: Label
var end_reason: Label
var end_stats: Label
var gaze_label: Label
var gaze_bar_bg: ColorRect
var gaze_bar_fill: ColorRect
var info_label: Label
var hint_label: Label
var damage_tint: ColorRect

var _hit_flash := 0.0
var _last_state := ""
var _player_mesh: MeshInstance3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for node_name in ["Player", "eye", "SphereEmitter"]:
		var n := get_node_or_null(node_name)
		if n:
			n.process_mode = Node.PROCESS_MODE_PAUSABLE

	_player_mesh = player.get_node_or_null("MeshInstance3D") as MeshInstance3D
	lives = max_lives
	_resolve_seed()
	_ensure_restart_action()
	_build_hud()
	_build_end_screen()
	_load_best_time()
	_update_difficulty()
	_spawn_keys.call_deferred()
	_update_hud()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("restart"):
		_restart()
		return

	_tick_feedback(delta)

	if game_ended or not player:
		return

	run_time += delta
	_update_stillness()
	_update_darkness(delta)
	_update_invulnerability(delta)
	_update_warnings()
	_update_gaze_hud()
	_update_info()



func collect_key() -> void:
	if game_ended:
		return
	keys_collected += 1
	_update_difficulty()
	_update_hud()
	if keys_collected >= total_keys:
		_end_game("CHAMBER CLEARED", "All %d keys collected in %s" % [total_keys, _fmt_time(run_time)], Color(0.0, 0.25, 0.1, 0.7))


func take_hit(reason: String) -> void:
	if game_ended or invuln_time > 0.0:
		return
	lives -= 1
	invuln_time = INVULN_TIME
	_hit_flash = 1.0
	_update_hud()
	if lives <= 0:
		game_over(reason)


func game_over(reason: String) -> void:
	_end_game("GAME OVER", reason, Color(0.35, 0.0, 0.0, 0.75))


func _end_game(title: String, reason: String, tint: Color) -> void:
	if game_ended:
		return
	game_ended = true
	darkness.color.a = 0.0   
	if damage_tint:
		damage_tint.color = Color(0.0, 0.0, 0.0, 0.0)
	if _player_mesh:
		_player_mesh.visible = true

	if title.begins_with("CHAMBER") and (best_time <= 0.0 or run_time < best_time):
		best_time = run_time
		_save_best_time()

	end_title.text = title
	end_reason.text = reason
	end_stats.text = "TIME %s        BEST %s        SEED %d" % [_fmt_time(run_time), _fmt_time(best_time), run_seed]
	end_tint.color = tint
	end_layer.visible = true

	for beam in get_tree().get_nodes_in_group("beams"):
		beam.queue_free()

	get_tree().paused = true


func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _new_run() -> void:
	run_seed = 0
	_restart()


func _resolve_seed() -> void:
	if fixed_seed > 0:
		run_seed = fixed_seed
	elif run_seed <= 0:
		run_seed = randi() % 999999 + 1
	seed(run_seed)


func _load_best_time() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_time = maxf(float(cfg.get_value("run", "best_time", 0.0)), 0.0)


func _save_best_time() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("run", "best_time", best_time)
	cfg.save(SAVE_PATH)


func _fmt_time(seconds: float) -> String:
	if seconds <= 0.0:
		return "--:--"
	return "%d:%04.1f" % [int(seconds / 60.0), fmod(seconds, 60.0)]



func _update_stillness() -> void:
	var open: bool = player.still_time >= key_arm_time
	if open != keys_open:
		keys_open = open
		_update_hud()

	var state := _state_text()
	if state != _last_state:
		_last_state = state
		_update_hud()


func _update_darkness(delta: float) -> void:
	var target := 0.0 if player.is_moving else clampf(player.still_time / DARKNESS_RAMP, 0.0, MAX_DARKNESS)
	var col := darkness.color
	col.a = lerpf(col.a, target, 6.0 * delta)
	
	var lock := 0.0
	if eye:
		lock = clampf((eye.gaze - eye.lock_fraction) / maxf(1.0 - eye.lock_fraction, 0.01), 0.0, 1.0)
	col.r = lerpf(0.02, 0.22, lock)
	col.g = 0.02
	col.b = 0.03
	darkness.color = col

	if room_light:
		var target_energy := 0.9 if player.is_moving else 0.12
		room_light.light_energy = lerpf(room_light.light_energy, target_energy, 6.0 * delta)



func _update_warnings() -> void:
	var lit := 1.0 - clampf(darkness.color.a / MAX_DARKNESS, 0.0, 1.0)
	var visibility := lerpf(0.35, 1.0, lit)
	if sphere_emitter:
		sphere_emitter.warning_visibility = visibility
	if eye:
		eye.room_glow = visibility


func _update_invulnerability(delta: float) -> void:
	if invuln_time > 0.0:
		invuln_time = maxf(invuln_time - delta, 0.0)
	if _player_mesh:
		_player_mesh.visible = invuln_time <= 0.0 or int(invuln_time * 12.0) % 2 == 0


func _tick_feedback(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(_hit_flash - delta * 2.2, 0.0)
	if damage_tint:
		damage_tint.color = Color(0.7, 0.02, 0.02, _hit_flash * 0.5)


func _update_difficulty() -> void:
	var t := clampf(float(keys_collected) / float(maxi(total_keys, 1)), 0.0, 1.0)
	if sphere_emitter:
		sphere_emitter.spawn_interval = lerpf(1.6, 0.85, t)
		sphere_emitter.fall_speed = lerpf(5.5, 8.0, t)
		sphere_emitter.min_lead_time = lerpf(1.4, 0.9, t)
		sphere_emitter.target_radius = lerpf(2.2, 3.2, t)
	if eye:
		eye.max_gaze_time = lerpf(3.4, 2.0, t)
		eye.follow_speed = lerpf(2.8, 5.2, t)



func _update_hud() -> void:
	if status_label == null:
		return
	# Bullet, not a heart: the fallback font has no U+2665 and would draw tofu.
	var hearts: String = "•".repeat(maxi(lives, 0))
	if hearts.is_empty():
		hearts = "-"
	status_label.text = "KEYS: %d / %d     LIVES: %s     |     %s" % [keys_collected, total_keys, hearts, _state_text()]


func _state_text() -> String:
	if player != null and not player.has_moved:
		return "MOVE TO BEGIN"
	if keys_open:
		return "STILL - KEYS OPEN"
	if player != null and player.is_moving:
		return "MOVING - KEYS SEALED"
	return "HOLD STILL..."


func _update_gaze_hud() -> void:
	if gaze_bar_fill == null:
		return
	var g: float = clampf(eye.gaze, 0.0, 1.0) if eye else 0.0
	gaze_bar_fill.size = Vector2(GAZE_BAR_SIZE.x * g, GAZE_BAR_SIZE.y)
	gaze_bar_fill.color = Color(0.3, 0.85, 0.35).lerp(Color(1.0, 0.12, 0.05), g)


func _update_info() -> void:
	if info_label == null:
		return
	info_label.text = "TIME %s     BEST %s     SEED %d" % [_fmt_time(run_time), _fmt_time(best_time), run_seed]


func _build_hud() -> void:
	var ui := get_node_or_null("UI")
	if ui == null or status_label == null:
		return
	status_label.add_theme_font_size_override("font_size", 20)

	gaze_label = Label.new()
	gaze_label.text = "THE EYE"
	gaze_label.add_theme_font_size_override("font_size", 14)
	gaze_label.offset_left = 24.0
	gaze_label.offset_top = 54.0
	gaze_label.offset_right = 140.0
	gaze_label.offset_bottom = 74.0
	ui.add_child(gaze_label)

	gaze_bar_bg = ColorRect.new()
	gaze_bar_bg.color = Color(1.0, 1.0, 1.0, 0.12)
	gaze_bar_bg.offset_left = 24.0
	gaze_bar_bg.offset_top = 76.0
	gaze_bar_bg.offset_right = 24.0 + GAZE_BAR_SIZE.x
	gaze_bar_bg.offset_bottom = 76.0 + GAZE_BAR_SIZE.y
	gaze_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(gaze_bar_bg)

	gaze_bar_fill = ColorRect.new()
	gaze_bar_fill.color = Color(0.3, 0.85, 0.35)
	gaze_bar_fill.offset_left = 24.0
	gaze_bar_fill.offset_top = 76.0
	gaze_bar_fill.offset_right = 24.0
	gaze_bar_fill.offset_bottom = 76.0 + GAZE_BAR_SIZE.y
	gaze_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(gaze_bar_fill)

	info_label = Label.new()
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info_label.add_theme_font_size_override("font_size", 16)
	info_label.anchor_left = 1.0
	info_label.anchor_right = 1.0
	info_label.offset_left = -360.0
	info_label.offset_top = 18.0
	info_label.offset_right = -24.0
	info_label.offset_bottom = 44.0
	ui.add_child(info_label)

	hint_label = Label.new()
	hint_label.text = HINT_TEXT
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 15)
	hint_label.anchor_top = 1.0
	hint_label.anchor_bottom = 1.0
	hint_label.anchor_right = 1.0
	hint_label.offset_top = -44.0
	hint_label.offset_bottom = -16.0
	ui.add_child(hint_label)

	damage_tint = ColorRect.new()
	damage_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_tint.color = Color(0.0, 0.0, 0.0, 0.0)
	damage_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(damage_tint)

	_legible(status_label)
	_legible(gaze_label)
	_legible(info_label)
	_legible(hint_label)


func _legible(label: Label) -> void:
	if label == null:
		return
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	label.add_theme_constant_override("outline_size", 6)


func _ensure_restart_action() -> void:
	if InputMap.has_action("restart"):
		return
	InputMap.add_action("restart")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_R
	InputMap.action_add_event("restart", ev)



func _build_end_screen() -> void:
	end_layer = CanvasLayer.new()
	end_layer.layer = 10
	end_layer.visible = false
	add_child(end_layer)

	end_tint = ColorRect.new()
	end_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	end_layer.add_child(end_tint)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	end_layer.add_child(center)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)

	end_title = Label.new()
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_title.add_theme_font_size_override("font_size", 72)
	box.add_child(end_title)

	end_reason = Label.new()
	end_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_reason.add_theme_font_size_override("font_size", 26)
	box.add_child(end_reason)

	end_stats = Label.new()
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_stats.add_theme_font_size_override("font_size", 18)
	box.add_child(end_stats)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)

	var again := Button.new()
	again.text = "Again (R)"
	again.custom_minimum_size = Vector2(170, 50)
	again.pressed.connect(_restart)
	row.add_child(again)

	var fresh := Button.new()
	fresh.text = "New Run"
	fresh.custom_minimum_size = Vector2(170, 50)
	fresh.pressed.connect(_new_run)
	row.add_child(fresh)



func _spawn_keys() -> void:
	await get_tree().physics_frame

	var placed: Array[Vector3] = []
	var player_xz := Vector2(player.global_position.x, player.global_position.z)
	var attempts := 0

	while placed.size() < total_keys and attempts < 500:
		attempts += 1
		var p := _random_key_position()

		if Vector2(p.x, p.z).distance_to(player_xz) < min_player_dist:
			continue

		var too_close := false
		for q in placed:
			if Vector2(p.x, p.z).distance_to(Vector2(q.x, q.z)) < min_key_spacing:
				too_close = true
				break
		if too_close:
			continue

		if not _is_clear(p):
			continue

		placed.append(p)

	while placed.size() < total_keys:
		placed.append(_random_key_position())

	for pos in placed:
		_make_key(pos)


func _random_key_position() -> Vector3:
	return Vector3(
		randf_range(-spawn_range, spawn_range),
		randf_range(key_hover_min, key_hover_max),
		randf_range(-spawn_range, spawn_range)
	)


func _is_clear(pos: Vector3) -> bool:
	var probe := SphereShape3D.new()
	probe.radius = KEY_CLEARANCE
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = probe
	params.transform = Transform3D(Basis(), Vector3(pos.x, KEY_HEIGHT, pos.z))
	params.collision_mask = 1        
	params.collide_with_areas = false
	params.collide_with_bodies = true
	return get_world_3d().direct_space_state.intersect_shape(params, 1).is_empty()


func _make_key(pos: Vector3) -> void:
	var key := CollectibleKey.new()
	key.arm_time = key_arm_time
	key.collected.connect(_on_key_collected)
	add_child(key)
	key.global_position = pos


func _on_key_collected(_key: Area3D) -> void:
	collect_key()
