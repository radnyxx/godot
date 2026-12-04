extends Node3D

## falling spheres
## just falling speheres tbh... </3

const SPHERE_RADIUS := 0.35
const PLAYER_LAYER := 2     
const GROUND_PROBE := 0.45  

@export var spawn_interval := 1.5
@export var fall_speed := 6.0
@export var min_lead_time := 1.4      
@export var target_radius := 2.2      
@export var spread_range := 6.0       
@export var show_markers := true      



var warning_visibility := 1.0

var timer := 0.0

var _player: CharacterBody3D = null


func _process(delta: float) -> void:
	timer += delta
	if timer >= spawn_interval:
		timer = 0.0
		_spawn_sphere()


func _spawn_sphere() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return

	var landing := _pick_landing()
	var start_y := global_position.y

	var area := Area3D.new()
	area.process_mode = Node.PROCESS_MODE_PAUSABLE
	area.collision_layer = 0
	area.collision_mask = PLAYER_LAYER

	var mesh_node := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = SPHERE_RADIUS
	sphere.height = SPHERE_RADIUS * 2.0
	sphere.rings = 10
	sphere.radial_segments = 12
	mesh_node.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.32, 0.04)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.25, 0.0)
	mat.emission_energy_multiplier = 2.2
	mesh_node.material_override = mat

	var col_node := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = SPHERE_RADIUS
	col_node.shape = shape

	area.add_child(mesh_node)
	area.add_child(col_node)

	scene.add_child(area)
	area.global_position = Vector3(landing.x, start_y, landing.y)
	area.body_entered.connect(_on_sphere_body_entered)

	var marker: MeshInstance3D = null
	if show_markers and warning_visibility > 0.05:
		marker = _make_marker(scene, Vector3(landing.x, 0.03, landing.y))

	var end_pos := Vector3(landing.x, SPHERE_RADIUS, landing.y)
	var duration := maxf(min_lead_time, (start_y - SPHERE_RADIUS) / maxf(fall_speed, 0.1))

	var tween := create_tween()
	tween.tween_property(area, "global_position", end_pos, duration)
	tween.tween_callback(func() -> void:
		area.queue_free()
		if is_instance_valid(marker):
			marker.queue_free()
	)


func _pick_landing() -> Vector2:
	var player := _get_player()
	if player == null:
		return Vector2(randf_range(-spread_range, spread_range), randf_range(-spread_range, spread_range))

	var base := Vector2(player.global_position.x, player.global_position.z)
	for i in 8:
		var angle := randf() * TAU
		var distance := randf_range(0.3, maxf(target_radius, 0.4))
		var p := base + Vector2(cos(angle), sin(angle)) * distance
		p = p.clamp(Vector2(-11.0, -11.0), Vector2(11.0, 11.0))
		if _is_clear_ground(p):
			return p
	return base


func _is_clear_ground(p: Vector2) -> bool:
	var probe := SphereShape3D.new()
	probe.radius = GROUND_PROBE
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = probe
	params.transform = Transform3D(Basis(), Vector3(p.x, SPHERE_RADIUS, p.y))
	params.collision_mask = 1     
	params.collide_with_areas = false
	params.collide_with_bodies = true
	return get_world_3d().direct_space_state.intersect_shape(params, 1).is_empty()


func _get_player() -> CharacterBody3D:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	return _player


func _make_marker(scene: Node, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.5
	disc.height = 0.02
	m.mesh = disc

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.25, 0.05, 0.6 * warning_visibility)
	m.material_override = mat

	scene.add_child(m)
	m.global_position = pos
	return m


func _on_sphere_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return

	var scene := get_tree().current_scene
	if scene == null:
		return

	if scene.has_method("take_hit"):
		scene.take_hit("CRUSHED BY A FALLING SPHERE")

	# Flavour: the Eye always gets the last word.
	var eye_node := scene.get_node_or_null("eye")
	if eye_node == null:
		eye_node = scene.get_node_or_null("Eye")
	if eye_node and eye_node.has_method("zap_visual"):
		eye_node.zap_visual(body.global_position)
