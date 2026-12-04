extends Node3D

## The Eyeyeyahahahahahaha *laungh in pure evil*
## It gathers gaze only while the player is BOTH still and in its sight line,
## so there are two ways out: keep moving OR put a wall between you and it
## hovers below the wall tops, so any wall blocks the line...
## When the gaze fills, the Eye locks on and fires at the spot it has been
## tracking, the only way to escape it is to dodge by sprinting in it's face <3

const CALM_COLOR := Color(0.35, 0.18, 0.14)
const GLOW_ORANGE_RED := Color(1.0, 0.22, 0.03)
const LOCK_COLOR := Color(1.0, 0.07, 0.0)

enum Phase { CALM, TRACKING, LOCKED }

@export var player: CharacterBody3D
@export var max_gaze_time := 3.4      
@export var hover_height := 3.4       
@export var drift_radius := 1.6       
@export var follow_speed := 3.0
@export var drain_multiplier := 2.2   
@export var lock_fraction := 0.6      
@export var aim_track_speed := 2.6    
@export var dodge_distance := 0.9     
@export var sight_height := 0.9       
@export var fire_cooldown := 1.4      

@onready var core: MeshInstance3D = get_node_or_null("Core")
@onready var pupil: Node3D = get_node_or_null("MeshInstance3D2")
@onready var light: OmniLight3D = get_node_or_null("OmniLight3D")

var core_mat: StandardMaterial3D
var gaze := 0.0
var phase := Phase.CALM
var is_firing_laser := false
var room_glow := 1.0                  # 1 = lit room, 0 = pitch dark (set by main)

var _cooldown := 0.0
var _aim_valid := false
var _aim_point := Vector3.ZERO
var _pupil_rest := Vector3.ZERO

var _aura: MeshInstance3D
var _aura_mat: ShaderMaterial
var _pupil_mat: StandardMaterial3D


func _ready() -> void:
	if core == null:
		for c in get_children():
			if c is MeshInstance3D and c != pupil:
				core = c
				break

	core_mat = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	core_mat.emission_enabled = true
	if core:
		core.material_override = core_mat
	else:
		push_warning("eye.gd: no core mesh found, eye will not glow")

	if pupil:
		_pupil_rest = pupil.position
		_give_pupil_glow()

	_build_aura()
	if light:
		light.omni_range = 8.0


func _process(delta: float) -> void:
	if is_firing_laser:
		return

	if not player:
		player = get_tree().get_first_node_in_group("player") as CharacterBody3D
		if not player:
			return

	var chest := player.global_position + Vector3(0.0, sight_height, 0.0)
	var in_sight := _has_line_of_sight(chest)

	if _cooldown > 0.0:
		_cooldown -= delta
	var building: bool = player.has_moved and not player.is_moving and in_sight and _cooldown <= 0.0
	var rate := 1.0 / maxf(max_gaze_time, 0.05)
	gaze = clampf(gaze + (rate if building else -rate * drain_multiplier) * delta, 0.0, 1.0)

	if gaze >= lock_fraction:
		phase = Phase.LOCKED
	elif gaze > 0.02:
		phase = Phase.TRACKING
	else:
		phase = Phase.CALM

	_update_hover(delta)
	_update_aim(delta, chest)
	_update_look(delta, chest)
	_update_body(delta)

	if gaze >= 1.0:
		_fire_gaze()


func _has_line_of_sight(to: Vector3) -> bool:
	var params := PhysicsRayQueryParameters3D.create(global_position, to)
	params.collision_mask = 1        # world geometry only; the player is on layer 2
	return get_world_3d().direct_space_state.intersect_ray(params).is_empty()


func _give_pupil_glow() -> void:
	var pupil_mesh := pupil as MeshInstance3D
	if pupil_mesh == null:
		return
	_pupil_mat = StandardMaterial3D.new()
	_pupil_mat.albedo_color = Color(1.0, 0.78, 0.4)
	_pupil_mat.emission_enabled = true
	_pupil_mat.emission = Color(1.0, 0.6, 0.15)
	_pupil_mat.emission_energy_multiplier = 1.6
	pupil_mesh.material_override = _pupil_mat


func _build_aura() -> void:
	_aura = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.35
	sphere.height = 2.7
	sphere.rings = 16
	sphere.radial_segments = 24
	_aura.mesh = sphere

	_aura_mat = ShaderMaterial.new()
	_aura_mat.shader = preload("res://eye_glow.gdshader")
	_aura_mat.set_shader_parameter("glow_color", GLOW_ORANGE_RED)
	_aura_mat.set_shader_parameter("strength", 0.9)
	_aura_mat.set_shader_parameter("rim", 1.4)
	_aura.material_override = _aura_mat
	add_child(_aura)


func _update_hover(delta: float) -> void:
	var wander := 0.35 if phase != Phase.LOCKED else 0.06
	var target_x := clampf(player.global_position.x * wander, -drift_radius, drift_radius)
	var target_z := clampf(player.global_position.z * wander, -drift_radius, drift_radius)
	global_position = global_position.lerp(Vector3(target_x, hover_height, target_z), follow_speed * delta)


func _update_aim(delta: float, chest: Vector3) -> void:
	if not _aim_valid:
		_aim_point = chest
		_aim_valid = true
	else:
		_aim_point = _aim_point.lerp(chest, clampf(aim_track_speed * delta, 0.0, 1.0))


func _update_look(delta: float, chest: Vector3) -> void:
	var to_player := chest - global_position
	if phase == Phase.CALM:
		rotation.y += 0.5 * delta
	elif to_player.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(to_player.x, to_player.z), 6.0 * delta)

	if pupil:
		pupil.rotation.z += (1.2 + gaze * 4.0) * delta
		var local := global_transform.basis.inverse() * to_player
		if local.length() > 0.001:
			pupil.position = _pupil_rest + local.normalized() * 0.12 * gaze


func _update_body(delta: float) -> void:
	var light_scale := 0.35 + 0.65 * room_glow

	var tint := GLOW_ORANGE_RED
	var flare := 0.25 + gaze * 1.2
	if phase == Phase.LOCKED:
		tint = LOCK_COLOR
		flare = 1.6 + 0.7 * (0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 26.0))

	core_mat.albedo_color = CALM_COLOR.lerp(tint, 0.3 + 0.7 * gaze)
	core_mat.emission = tint
	core_mat.emission_energy_multiplier = 1.0 + flare * 5.0
	if _pupil_mat:
		_pupil_mat.emission = tint
		_pupil_mat.emission_energy_multiplier = 1.6 + flare * 3.0

	if _aura_mat:
		var strength := (0.75 + gaze * 0.9) * (0.75 + 0.25 * light_scale)
		_aura_mat.set_shader_parameter("glow_color", tint)
		_aura_mat.set_shader_parameter("strength", clampf(strength, 0.0, 1.6))
		_aura.scale = Vector3.ONE * (1.0 + gaze * 0.35)

	if light:
		light.light_color = tint
		light.light_energy = (0.9 + flare * 4.5) * light_scale

	scale = scale.lerp(Vector3.ONE * (1.0 + gaze * 0.55), 6.0 * delta)


func _fire_gaze() -> void:
	if is_firing_laser:
		return
	is_firing_laser = true

	var chest := player.global_position + Vector3(0.0, sight_height, 0.0)
	var dodged: bool = chest.distance_to(_aim_point) > dodge_distance
	_spawn_beam(_aim_point if dodged else chest, 0.14)

	if not dodged:
		var main := get_tree().current_scene
		if main and main.has_method("take_hit"):
			main.take_hit("yuh just got consumed by the gaze")

	var tween := create_tween()
	tween.tween_interval(0.5)
	tween.tween_callback(_after_fire)


func _after_fire() -> void:
	is_firing_laser = false
	gaze = 0.0
	phase = Phase.CALM
	_cooldown = fire_cooldown
	_aim_valid = false


func zap_visual(target: Vector3) -> void:
	_spawn_beam(target, 0.1)


func _spawn_beam(target: Vector3, thickness: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return

	var start := global_position
	var distance := start.distance_to(target)

	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = thickness
	cyl.bottom_radius = thickness
	cyl.height = maxf(distance, 0.1)
	beam.mesh = cyl

	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(1.0, 0.15, 0.05)
	beam_mat.emission_enabled = true
	beam_mat.emission = Color(1.0, 0.15, 0.05)
	beam_mat.emission_energy_multiplier = 6.0
	beam.material_override = beam_mat

	scene.add_child(beam)
	beam.add_to_group("beams")
	beam.global_position = start.lerp(target, 0.5)
	if distance > 0.01:
		beam.look_at(target, Vector3.UP)
		beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)

	var tween := beam.create_tween()
	tween.tween_interval(0.35)
	tween.tween_callback(beam.queue_free)
