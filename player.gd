extends CharacterBody3D
 
const SPEED := 6.0
const JUMP_VELOCITY := 8.0
const GRAVITY := 22.0
const MOVING_THRESHOLD := 0.25
 
var is_moving := false
var still_time := 0.0
var spawn_position := Vector3.ZERO
var has_moved := false
 
 
func _ready() -> void:
	add_to_group("player")
	spawn_position = global_position
 
 
func _physics_process(delta: float) -> void:
	var input_2d := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	velocity.x = input_2d.x * SPEED
	velocity.z = input_2d.y * SPEED
 
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("ui_accept"):   # Space
		velocity.y = JUMP_VELOCITY
 
	move_and_slide()
 
	if global_position.y < -10.0:
		global_position = spawn_position
		velocity = Vector3.ZERO
 
	var real := get_real_velocity()
	is_moving = Vector2(real.x, real.z).length() > MOVING_THRESHOLD
 
	if is_moving:
		has_moved = true
		still_time = 0.0
	elif has_moved:
		still_time += delta
 
