class_name CollectibleKey
extends Area3D

## A chamber key.
##
## While the player is in motion the key is SEALED: it sits dim, turns slowly and
## touching it does nothing. Stand still for `arm_time` seconds and every key in
## the room unseals at once - bright, fast-spinning - and can be taken. That is the
## whole trading loop: stillness buys keys, but stillness is what feeds the Eye.

signal collected(key: Area3D)

const SEALED_ALBEDO := Color(0.45, 0.4, 0.22)
const OPEN_ALBEDO := Color(1.0, 0.94, 0.3)
const GLOW := Color(1.0, 0.82, 0.12)
const SEALED_SPIN := 0.6
const OPEN_SPIN := 3.4

@export var arm_time := 0.45                        # seconds of stillness needed to unseal
@export var grab_size := Vector3(2.2, 3.0, 2.2)     # generous: no pixel-perfect standing

var is_open := false

var _mesh: MeshInstance3D
var _mat: StandardMaterial3D
var _player: Node = null
var _taken := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	name = "Key"
	# Only the player's layer counts as a pickup: keys ignore the floor and walls.
	collision_layer = 0
	collision_mask = 2
	add_to_group("keys")

	_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 0.5, 0.5)
	_mesh.mesh = box

	_mat = StandardMaterial3D.new()
	_mat.albedo_color = SEALED_ALBEDO
	_mat.emission_enabled = true
	_mat.emission = GLOW
	_mat.emission_energy_multiplier = 0.3
	_mesh.material_override = _mat
	add_child(_mesh)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = grab_size
	col.shape = shape
	add_child(col)

	_player = get_tree().get_first_node_in_group("player")


func _physics_process(delta: float) -> void:
	if _taken:
		return

	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if not is_instance_valid(_player):
			return

	var inside := _player_inside()

	var should_open: bool = _player.still_time >= arm_time
	if should_open != is_open:
		is_open = should_open
		_set_open(is_open)

	_mesh.rotate_y(delta * (OPEN_SPIN if is_open else SEALED_SPIN))

	if is_open:
		# Polled rather than using body_entered: a key can unseal while the player
		# is already standing in it, which never emits an "entered" signal.
		if inside:
			_take()
	elif inside:
		# "You are in the right spot - just stop": throb so it is clear the key is
		# waiting on your stillness rather than on you shuffling a step closer.
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 9.0)
		_mat.albedo_color = SEALED_ALBEDO.lerp(OPEN_ALBEDO, 0.3 * pulse)
		_mat.emission_energy_multiplier = 0.4 + 1.5 * pulse
	else:
		_mat.albedo_color = SEALED_ALBEDO
		_mat.emission_energy_multiplier = 0.3


func _player_inside() -> bool:
	for body in get_overlapping_bodies():
		if body.is_in_group("player"):
			return true
	return false


func _set_open(open: bool) -> void:
	if open:
		_mat.albedo_color = OPEN_ALBEDO
		_mat.emission_energy_multiplier = 3.4
		var pop := create_tween()
		pop.tween_property(_mesh, "scale", Vector3.ONE * 1.4, 0.08)
		pop.tween_property(_mesh, "scale", Vector3.ONE, 0.18)
	else:
		_mat.albedo_color = SEALED_ALBEDO
		_mat.emission_energy_multiplier = 0.3


func _take() -> void:
	if _taken:
		return
	_taken = true
	set_deferred("monitoring", false)
	collected.emit(self)
	queue_free()
