extends Node3D

const RACER_SCRIPT = preload("res://scripts/racer.gd")
const RX := 48.0
const RZ := 67.0
const HALF_WIDTH := 8.0
const SEGMENTS := 112
const TOTAL_LAPS := 3

var racer: CharacterBody3D
var camera: Camera3D
var overlay: ColorRect
var overlay_title: Label
var overlay_body: Label
var overlay_button: Button
var speed_label: Label
var lap_label: Label
var time_label: Label
var hint_label: Label
var road_material: StandardMaterial3D
var rail_material: StandardMaterial3D
var stripe_material: StandardMaterial3D
var race_active := false
var race_seconds := 0.0
var best_seconds := 0.0
var laps_done := 0
var next_gate := 1


func _ready() -> void:
	_setup_input()
	_setup_materials()
	_setup_environment()
	_build_track()
	_build_racer()
	_build_camera()
	_build_ui()
	_refresh_hud()


func _process(delta: float) -> void:
	if race_active:
		race_seconds += delta
		_refresh_hud()
	_update_camera(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and race_active:
			_pause_race()
		elif (event.keycode == KEY_ENTER or event.keycode == KEY_SPACE) and overlay.visible:
			_on_overlay_button()


func _setup_input() -> void:
	_add_keys("accelerate", [KEY_W, KEY_UP])
	_add_keys("reverse", [KEY_S, KEY_DOWN])
	_add_keys("steer_left", [KEY_A, KEY_LEFT])
	_add_keys("steer_right", [KEY_D, KEY_RIGHT])


func _add_keys(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for code in keys:
		var key_event := InputEventKey.new()
		key_event.keycode = code
		InputMap.action_add_event(action, key_event)


func _setup_materials() -> void:
	road_material = _material(Color("#343a36"), 0.95)
	rail_material = _material(Color("#a5ad82"), 0.58, 0.2)
	stripe_material = _material(Color("#d8d1b3"), 0.72)


func _material(color: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = roughness
	result.metallic = metallic
	return result


func _setup_environment() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#526b72")
	sky_material.sky_horizon_color = Color("#d39b72")
	sky_material.ground_bottom_color = Color("#18221e")
	sky_material.ground_horizon_color = Color("#758176")
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#87917c")
	environment.ambient_light_energy = 0.5
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	add_child(world)

	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees = Vector3(-35.0, -28.0, 0.0)
	sunlight.light_color = Color("#ffdaa8")
	sunlight.light_energy = 1.15
	sunlight.shadow_enabled = true
	add_child(sunlight)

	var ground := MeshInstance3D.new()
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(260.0, 300.0)
	ground.mesh = ground_mesh
	ground.material_override = _material(Color("#26352b"), 1.0)
	ground.position.y = -0.62
	add_child(ground)
	var ground_body := StaticBody3D.new()
	var ground_collider := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(260.0, 1.0, 300.0)
	ground_collider.shape = ground_box
	ground_collider.position.y = -0.62
	ground_body.add_child(ground_collider)
	add_child(ground_body)


func _build_track() -> void:
	var asphalt := MeshInstance3D.new()
	asphalt.name = "CircuitAsphalt"
	asphalt.mesh = _ring_mesh(RX + HALF_WIDTH, RZ + HALF_WIDTH, RX - HALF_WIDTH, RZ - HALF_WIDTH)
	asphalt.material_override = road_material
	add_child(asphalt)

	var physics := StaticBody3D.new()
	physics.name = "TrackAndBarriers"
	add_child(physics)
	for i in SEGMENTS:
		var a := TAU * float(i) / float(SEGMENTS)
		var b := TAU * float(i + 1) / float(SEGMENTS)
		var p0 := _point((a + b) * 0.5, 0.0)
		var diff := _point(b, 0.0) - _point(a, 0.0)
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(HALF_WIDTH * 2.2, 0.35, diff.length() + 0.7)
		collider.shape = shape
		collider.position = p0 + Vector3.UP * -0.18
		collider.rotation.y = _yaw_from_forward(diff)
		physics.add_child(collider)

		if i % 2 == 0:
			var dash := MeshInstance3D.new()
			var dash_mesh := BoxMesh.new()
			dash_mesh.size = Vector3(0.2, 0.025, 1.55)
			dash.mesh = dash_mesh
			dash.material_override = stripe_material
			dash.position = _point(a, 0.0) + Vector3.UP * 0.025
			dash.rotation.y = _yaw_from_forward(diff)
			add_child(dash)
	_build_barriers(physics)
	_build_start()
	_build_checkpoints()
	_build_trees()


func _ring_mesh(outer_x: float, outer_z: float, inner_x: float, inner_z: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEGMENTS:
		var a := TAU * float(i) / float(SEGMENTS)
		var b := TAU * float(i + 1) / float(SEGMENTS)
		var oa := Vector3(outer_x * sin(a), 0.0, outer_z * cos(a))
		var ob := Vector3(outer_x * sin(b), 0.0, outer_z * cos(b))
		var ia := Vector3(inner_x * sin(a), 0.0, inner_z * cos(a))
		var ib := Vector3(inner_x * sin(b), 0.0, inner_z * cos(b))
		tool.add_vertex(oa)
		tool.add_vertex(ob)
		tool.add_vertex(ia)
		tool.add_vertex(ob)
		tool.add_vertex(ib)
		tool.add_vertex(ia)
	tool.generate_normals()
	return tool.commit()


func _point(angle: float, offset: float) -> Vector3:
	return Vector3((RX + offset) * sin(angle), 0.0, (RZ + offset) * cos(angle))


func _yaw_from_forward(direction: Vector3) -> float:
	return atan2(-direction.x, -direction.z)


func _build_barriers(physics: StaticBody3D) -> void:
	for side_value in [-1.0, 1.0]:
		var offset: float = float(side_value) * (HALF_WIDTH + 0.65)
		for i in SEGMENTS:
			var a := TAU * float(i) / float(SEGMENTS)
			var b := TAU * float(i + 1) / float(SEGMENTS)
			var p0 := _point(a, offset)
			var p1 := _point(b, offset)
			var diff := p1 - p0
			var rail := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(0.34, 0.78, diff.length() + 0.15)
			rail.mesh = mesh
			rail.material_override = rail_material
			rail.position = (p0 + p1) * 0.5 + Vector3.UP * 0.44
			rail.rotation.y = _yaw_from_forward(diff)
			add_child(rail)
			var collider := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(0.55, 1.1, diff.length() + 0.25)
			collider.shape = shape
			collider.position = (p0 + p1) * 0.5 + Vector3.UP * 0.52
			collider.rotation.y = _yaw_from_forward(diff)
			physics.add_child(collider)


func _build_start() -> void:
	var start_line := MeshInstance3D.new()
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(HALF_WIDTH * 1.9, 0.06, 1.2)
	start_line.mesh = line_mesh
	start_line.material_override = stripe_material
	start_line.position = Vector3(0.0, 0.05, RZ)
	add_child(start_line)
	var sign := Label3D.new()
	sign.text = "QUIET  /  GRAND PRIX"
	sign.font_size = 48
	sign.pixel_size = 0.012
	sign.modulate = Color("#d9dfc2")
	sign.position = Vector3(0.0, 8.0, RZ - 8.0)
	sign.rotation.y = PI
	add_child(sign)


func _build_checkpoints() -> void:
	for i in 8:
		var angle := TAU * float(i) / 8.0
		var gate := Area3D.new()
		gate.name = "Checkpoint_%02d" % i
		gate.position = _point(angle, 0.0) + Vector3.UP * 2.2
		var tangent := _point(angle + 0.01, 0.0) - _point(angle - 0.01, 0.0)
		gate.rotation.y = _yaw_from_forward(tangent)
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(HALF_WIDTH * 2.0, 5.2, 4.0)
		collision.shape = shape
		gate.add_child(collision)
		gate.body_entered.connect(_on_gate_entered.bind(i))
		add_child(gate)


func _build_trees() -> void:
	var trunk_material := _material(Color("#594536"), 0.92)
	var leaf_material := _material(Color("#526a4d"), 0.9)
	for i in 36:
		var angle := TAU * float(i) / 36.0
		var at := _point(angle, HALF_WIDTH + 10.0 + fmod(float(i * 17), 9.0))
		var trunk := MeshInstance3D.new()
		var trunk_mesh := CylinderMesh.new()
		trunk_mesh.top_radius = 0.35
		trunk_mesh.bottom_radius = 0.62
		trunk_mesh.height = 4.2 + fmod(float(i * 13), 2.4)
		trunk.mesh = trunk_mesh
		trunk.material_override = trunk_material
		trunk.position = at + Vector3.UP * 2.0
		add_child(trunk)
		var crown := MeshInstance3D.new()
		var crown_mesh := SphereMesh.new()
		crown_mesh.radius = 2.2 + fmod(float(i * 7), 1.1)
		crown_mesh.height = crown_mesh.radius * 1.7
		crown.mesh = crown_mesh
		crown.material_override = leaf_material
		crown.position = at + Vector3.UP * 5.2
		add_child(crown)


func _build_racer() -> void:
	racer = RACER_SCRIPT.new()
	racer.name = "PlayerCar"
	add_child(racer)
	racer.call("reset_car", Vector3(0.0, 0.15, RZ - 4.8), -PI / 2.0)
	racer.connect("crashed", _on_crashed)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "ChaseCamera"
	camera.current = true
	camera.fov = 72.0
	add_child(camera)
	camera.global_position = racer.global_position + Vector3(0.0, 6.5, 12.0)
	camera.look_at(racer.global_position + Vector3.UP, Vector3.UP)


func _update_camera(delta: float) -> void:
	if not is_instance_valid(racer):
		return
	var backward := racer.global_transform.basis.z.normalized()
	var desired := racer.global_position + backward * 10.5 + Vector3.UP * 5.2
	camera.global_position = camera.global_position.lerp(desired, 1.0 - exp(-4.2 * delta))
	camera.look_at(racer.global_position + Vector3.UP + (-backward) * 4.0, Vector3.UP)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	var panel := PanelContainer.new()
	panel.position = Vector2(24.0, 22.0)
	panel.custom_minimum_size = Vector2(285.0, 132.0)
	_style_panel(panel, false)
	root.add_child(panel)
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 4)
	panel.add_child(stats)
	var brand := _label("QUIET CIRCUIT   /   01", 13, Color("#b8c697"))
	stats.add_child(brand)
	speed_label = _label("000  KM/H", 32, Color("#f0eee3"))
	stats.add_child(speed_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	stats.add_child(row)
	lap_label = _label("КРУГ  1 / 3", 13, Color("#a9ab9d"))
	row.add_child(lap_label)
	time_label = _label("00:00.00", 13, Color("#a9ab9d"))
	row.add_child(time_label)
	hint_label = _label("WASD / СТРЕЛКИ — ЕХАТЬ     ·     ESC — ПАУЗА", 12, Color("#d1d1c4"))
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint_label.position = Vector2(26.0, -44.0)
	root.add_child(hint_label)
	overlay = ColorRect.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.035, 0.045, 0.04, 0.72)
	root.add_child(overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(520.0, 310.0)
	_style_panel(card, true)
	center.add_child(card)
	var content := VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 14)
	card.add_child(content)
	var kicker := _label("ARCADE RACING  /  GODOT 3D", 12, Color("#b8c697"))
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(kicker)
	overlay_title = _label("ТИХИЙ КРУГ", 42, Color("#f0eee3"))
	overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(overlay_title)
	overlay_body = _label("Три круга по вечерней трассе.\nWASD или стрелки — управление.\nW — газ · S — тормоз / назад · A/D — поворот", 16, Color("#a9ab9d"))
	overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(overlay_body)
	overlay_button = Button.new()
	overlay_button.text = "СТАРТОВАТЬ   ↗"
	overlay_button.custom_minimum_size = Vector2(200.0, 48.0)
	overlay_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	overlay_button.add_theme_font_size_override("font_size", 15)
	overlay_button.add_theme_color_override("font_color", Color("#171914"))
	var button_style := StyleBoxFlat.new()
	button_style.bg_color = Color("#b8c697")
	button_style.set_corner_radius_all(3)
	button_style.content_margin_left = 22
	button_style.content_margin_right = 22
	overlay_button.add_theme_stylebox_override("normal", button_style)
	overlay_button.pressed.connect(_on_overlay_button)
	content.add_child(overlay_button)


func _style_panel(panel: PanelContainer, large: bool) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.09, 0.075, 0.92)
	style.border_color = Color(0.66, 0.71, 0.53, 0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 18 if large else 14
	style.content_margin_right = 18 if large else 14
	style.content_margin_top = 18 if large else 12
	style.content_margin_bottom = 18 if large else 12
	panel.add_theme_stylebox_override("panel", style)


func _label(text: String, size: int, color: Color) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	return result


func _on_overlay_button() -> void:
	if race_active:
		_pause_race()
	elif overlay_title.text == "ПАУЗА":
		_resume_race()
	else:
		_start_race()


func _start_race() -> void:
	race_active = true
	race_seconds = 0.0
	laps_done = 0
	next_gate = 1
	racer.call("reset_car", Vector3(0.0, 0.15, RZ - 4.8), -PI / 2.0)
	racer.set("controls_enabled", true)
	overlay.visible = false
	_refresh_hud()


func _pause_race() -> void:
	race_active = false
	racer.set("controls_enabled", false)
	overlay.visible = true
	overlay_title.text = "ПАУЗА"
	overlay_body.text = "Машина ждёт. Продолжай, когда будешь готов."
	overlay_button.text = "ПРОДОЛЖИТЬ"


func _resume_race() -> void:
	race_active = true
	racer.set("controls_enabled", true)
	overlay.visible = false


func _on_gate_entered(body: Node3D, index: int) -> void:
	if body != racer or not race_active or index != next_gate:
		return
	if index == 0:
		laps_done += 1
		if laps_done >= TOTAL_LAPS:
			_finish_race()
		else:
			next_gate = 1
	else:
		next_gate = (index + 1) % 8
	_refresh_hud()


func _finish_race() -> void:
	race_active = false
	racer.set("controls_enabled", false)
	if best_seconds == 0.0 or race_seconds < best_seconds:
		best_seconds = race_seconds
	overlay.visible = true
	overlay_title.text = "ФИНИШ"
	overlay_body.text = "Три круга позади.\nВремя: %s\nРекорд сессии: %s" % [_format_time(race_seconds), _format_time(best_seconds)]
	overlay_button.text = "ЕЩЁ КРУГ?"


func _on_crashed() -> void:
	hint_label.text = "ОСТОРОЖНО: БОРТИКИ НЕ ПРОПУСТЯТ"
	hint_label.add_theme_color_override("font_color", Color("#e1b58d"))
	get_tree().create_timer(1.7).timeout.connect(func() -> void:
		hint_label.text = "WASD / СТРЕЛКИ — ЕХАТЬ     ·     ESC — ПАУЗА"
		hint_label.add_theme_color_override("font_color", Color("#d1d1c4"))
	)


func _refresh_hud() -> void:
	if not is_instance_valid(speed_label):
		return
	speed_label.text = "%03d  KM/H" % roundi(absf(float(racer.get("speed"))) * 3.6)
	lap_label.text = "КРУГ  %d / %d" % [mini(laps_done + 1, TOTAL_LAPS), TOTAL_LAPS]
	time_label.text = _format_time(race_seconds)


func _format_time(seconds: float) -> String:
	var minutes := int(seconds) / 60
	var remainder := fmod(seconds, 60.0)
	return "%02d:%05.2f" % [minutes, remainder]
