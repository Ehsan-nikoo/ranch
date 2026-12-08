## Lines up the baked animals (models/beasts) next to the cow and horse, legs mid-stride.
##   godot --path . res://tools/beast_view.tscn -- --ids=a,b --amp=0.4 --yaw=deg
extends Node3D

func _ready() -> void:
	var ids := ["hen", "rooster", "rabbit", "fox", "sheep", "wolf", "deer", "elk", "bison"]
	var amp := 0.0
	var yaw := -70.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ids="):
			ids = Array(a.substr(6).split(","))
		if a.begins_with("--amp="):
			amp = float(a.substr(6))
		if a.begins_with("--yaw="):
			yaw = float(a.substr(6))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.72, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.8)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.5, 0.28)
	ground.material_override = gm
	add_child(ground)
	var x := 0.0
	var horse := MeshInstance3D.new()
	horse.mesh = HorseMesh.mesh()
	for s in horse.mesh.get_surface_count():
		horse.set_surface_override_material(s, HorseMesh.material(s, Color(0.55, 0.36, 0.22)))
	horse.rotation.y = deg_to_rad(yaw)
	add_child(horse)
	x += 2.2
	for id in ids:
		var mi := Beasts.make(id)
		mi.set_instance_shader_parameter("amp", amp)
		mi.set_instance_shader_parameter("phase", 0.8)
		var w := maxf(mi.get_aabb().size.x, mi.get_aabb().size.z)
		x += w * 0.5 + 0.3
		mi.position = Vector3(x, 0, 0)
		mi.rotation.y = deg_to_rad(yaw)
		add_child(mi)
		x += w * 0.5
	var cam := Camera3D.new()
	cam.fov = 30
	cam.position = Vector3(x * 0.5, 3.2, x * 1.15)
	add_child(cam)
	cam.look_at(Vector3(x * 0.5, 0.6, 0))
