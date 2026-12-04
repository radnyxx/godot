extends Camera3D

## Chase camera.

@export var offset := Vector3(0.0, 3.6, 4.6)  
@export var look_height := 0.9                 
@export var smooth := 6.0
@export var wall_margin := 0.35                
@export var min_distance := 1.6               

var target: Node3D


func _ready() -> void:
	current = true


func _process(delta: float) -> void:
	if not target:
		target = get_tree().get_first_node_in_group("player")
		if not target:
			return

	var anchor: Vector3 = target.global_position + Vector3(0.0, look_height, 0.0)
	var desired := _clear_of_walls(anchor, target.global_position + offset)

	global_position = global_position.lerp(desired, clampf(smooth * delta, 0.0, 1.0))
	if global_position.distance_to(anchor) > 0.05:
		look_at(anchor, Vector3.UP)


## Pulls the camera in when a wall is between it and the player.
func _clear_of_walls(from: Vector3, to: Vector3) -> Vector3:
	var params := PhysicsRayQueryParameters3D.create(from, to)
	params.collision_mask = 1        # world geometry: walls and floor
	var hit := get_world_3d().direct_space_state.intersect_ray(params)
	if hit.is_empty():
		return to

	var back := (to - from).normalized()
	var distance := maxf(from.distance_to(hit.position) - wall_margin, min_distance)
	return from + back * distance
