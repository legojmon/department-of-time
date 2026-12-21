extends Node3D
## Renders the wearer's face at several ages (C24, P33) and saves one PNG per age to the
## directory given as [code]--out=<dir>[/code] after [code]--[/code], then quits. Run it
## windowed (it needs a renderer).

const AGES: Array[float] = [31.0, 45.0, 60.0, 75.0, 90.0]

var _out_dir: String = "user://wearer_face"


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out_dir = argument.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.055)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var key: DirectionalLight3D = DirectionalLight3D.new()
	key.rotation = Vector3(-0.5, 0.6, 0.0)
	key.light_energy = 1.6
	add_child(key)
	var rim: OmniLight3D = OmniLight3D.new()
	rim.position = Vector3(-0.6, 1.9, -0.5)
	rim.light_color = Color(1.0, 0.8, 0.6)
	rim.light_energy = 1.5
	add_child(rim)
	var body: WearerBody = WearerBody.new()
	add_child(body)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 26.0
	add_child(camera)
	await get_tree().process_frame
	var head: Vector3 = body.head_position()
	camera.position = head + Vector3(0.12, -0.02, 0.75)
	camera.look_at(head, Vector3.UP)
	for age: float in AGES:
		body.years = age
		for _frame: int in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		image.save_png(_out_dir.path_join("face_%02d.png" % int(age)))
	camera.position = head + Vector3(0.0, -0.55, 2.6)
	camera.fov = 40.0
	camera.look_at(head + Vector3(0.0, -0.6, 0.0), Vector3.UP)
	for age: float in [31.0, 90.0]:
		body.years = age
		for _frame: int in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(
			_out_dir.path_join("full_%02d.png" % int(age))
		)
	get_tree().quit()
