extends CharacterBody3D
class_name ArcadeRacer

signal crashed

var speed := 0.0
var controls_enabled := false
var _was_on_wall := false
const MAX_SPEED := 38.0
const MAX_REVERSE := 11.0


func _ready() -> void:
	_build_car()


func _physics_process(delta: float) -> void:
	if not controls_enabled:
		velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
		velocity.y -= 9.8 * delta
		move_and_slide()
		return

	var throttle := Input.get_action_strength("accelerate") - Input.get_action_strength("reverse")
	var steering := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	if throttle > 0.0:
		speed = move_toward(speed, MAX_SPEED * throttle, 24.0 * delta)
	elif throttle < 0.0:
		var target := -MAX_REVERSE * -throttle
		speed = move_toward(speed, target, (42.0 if speed > 0.0 else 17.0) * delta)
	else:
		speed = move_toward(speed, 0.0, 8.5 * delta)

	var speed_factor := clampf(absf(speed) / 8.0, 0.0, 1.0)
	if speed_factor > 0.0:
		rotate_y(-steering * 1.65 * speed_factor * signf(speed) * delta)
	var forward := -global_transform.basis.z
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	velocity.y -= 9.8 * delta
	move_and_slide()

	var hit_wall := is_on_wall()
	if hit_wall and not _was_on_wall:
		crashed.emit()
		speed *= 0.48
	_was_on_wall = hit_wall


func reset_car(at: Vector3, yaw: float) -> void:
	global_position = at
	rotation = Vector3(0.0, yaw, 0.0)
	velocity = Vector3.ZERO
	speed = 0.0
	_was_on_wall = false


func _build_car() -> void:
	var paint := _material(Color("#b7d77f"), 0.28, 0.42)
	var dark := _material(Color("#202a24"), 0.72, 0.08)
	var glass := _material(Color("#6e9a98"), 0.18, 0.36)
	var tire := _material(Color("#171a18"), 0.96, 0.0)
	var lamp := _material(Color("#ffe7a4"), 0.22, 0.12)
	lamp.emission_enabled = true
	lamp.emission = Color("#f4cb70")
	lamp.emission_energy_multiplier = 1.6
	_add_box("Body", Vector3(1.9, 0.62, 3.8), Vector3(0.0, 0.72, 0.0), paint)
	_add_box("Nose", Vector3(1.52, 0.28, 1.15), Vector3(0.0, 0.92, -1.32), paint)
	_add_box("Cabin", Vector3(1.32, 0.68, 1.62), Vector3(0.0, 1.3, 0.12), dark)
	_add_box("Windshield", Vector3(1.18, 0.48, 0.08), Vector3(0.0, 1.42, -0.7), glass)
	_add_box("RearGlass", Vector3(1.14, 0.42, 0.08), Vector3(0.0, 1.41, 0.88), glass)
	_add_box("BumperFront", Vector3(1.92, 0.2, 0.18), Vector3(0.0, 0.48, -1.91), dark)
	_add_box("BumperRear", Vector3(1.92, 0.2, 0.18), Vector3(0.0, 0.48, 1.91), dark)
	_add_box("HeadlightL", Vector3(0.38, 0.16, 0.07), Vector3(-0.61, 0.8, -1.92), lamp)
	_add_box("HeadlightR", Vector3(0.38, 0.16, 0.07), Vector3(0.61, 0.8, -1.92), lamp)
	for side in [-1.0, 1.0]:
		for axle in [-1.25, 1.28]:
			var wheel := MeshInstance3D.new()
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.42
			cylinder.bottom_radius = 0.42
			cylinder.height = 0.26
			cylinder.radial_segments = 16
			wheel.mesh = cylinder
			wheel.material_override = tire
			wheel.position = Vector3(side * 0.99, 0.43, axle)
			wheel.rotation.z = PI / 2.0
			add_child(wheel)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.78, 0.9, 3.65)
	shape.shape = box
	shape.position.y = 0.72
	add_child(shape)


func _add_box(node_name: String, dimensions: Vector3, at: Vector3, material: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var box := BoxMesh.new()
	box.size = dimensions
	mesh_instance.mesh = box
	mesh_instance.material_override = material
	mesh_instance.position = at
	add_child(mesh_instance)


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = roughness
	result.metallic = metallic
	return result
