class_name StatusWindows
extends Control
## Places the status windows in the picture: one for what is aimed at, one for each chosen
## side of a transfer. Each stands beside its thing with a line to the port, the giving side
## to the left of it and the taking side to the right; a thing out of sight keeps its window
## at that edge of the picture. With one side left empty, the wearer stands in.

const EDGE: float = 44.0
## Gap between a port and the window beside it.
const APART: float = 118.0
## The order line and the T-01 keep the corners they are in.
const TOP: float = 132.0

var _tool: T01Tool
var _camera: Camera3D
var _probed: TimeVessel
var _quiet: bool = false
var _looked: StatusWindow
var _gives: StatusWindow
var _takes: StatusWindow
var _ports: Dictionary[StatusWindow, Vector2] = {}
var _moved_ms: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_looked = _window(StatusWindow.Role.LOOKED_AT)
	_gives = _window(StatusWindow.Role.GIVES)
	_takes = _window(StatusWindow.Role.TAKES)
	Events.transfer_started.connect(_on_started)
	Events.transfer_progress.connect(func(moved: int) -> void: _moved_ms = moved)
	Events.transfer_stopped.connect(_on_stopped)
	Events.coupling_changed.connect(_on_coupling_changed)


func bind(tool: T01Tool, camera: Camera3D) -> void:
	_tool = tool
	_camera = camera


## Tells the windows what is aimed at. [param quiet] leaves only the chosen sides.
func look_at_vessel(vessel: TimeVessel, quiet: bool) -> void:
	_probed = vessel
	_quiet = quiet


func _process(delta: float) -> void:
	if _tool == null or _camera == null:
		return
	var alone: bool = _tool.is_self_payment()
	var past: TimeVessel = _tool.past_target
	var future: TimeVessel = _tool.future_target
	_fill(_gives, _tool.coupled(T01Tool.SIDE_PAST) if alone and past == null else past)
	_fill(_takes, _tool.coupled(T01Tool.SIDE_FUTURE) if alone and future == null else future)
	_gives.remark = tr("slip.mine_out") if alone and past == null else ""
	_takes.remark = tr("slip.mine_in") if alone and future == null else ""
	_gives.change_ms = -_moved_ms
	_takes.change_ms = _moved_ms
	var chosen: bool = _probed != null and (_probed == past or _probed == future)
	_fill(_looked, null if chosen or _quiet else _probed)
	var idle: bool = not _tool.is_transferring()
	_looked.open = true
	_looked.offers_out = idle
	_looked.offers_in = idle
	# A chosen thing lists its choices again when it is aimed at with nothing running.
	_gives.open = idle and _probed != null and _probed == past
	_gives.offers_in = true
	_takes.open = idle and _probed != null and _probed == future
	_takes.offers_out = true
	for window: StatusWindow in [_gives, _takes, _looked]:
		var was: float = window.power()
		window.advance(delta)
		_place(window, delta, was <= 0.0)
	_part()
	queue_redraw()


func _draw() -> void:
	for window: StatusWindow in _ports:
		if not window.visible or window.power() < 0.6:
			continue
		var port: Vector2 = _ports[window]
		if port == Vector2.INF:
			continue
		var box: Rect2 = Rect2(window.position, window.extent())
		var from: Vector2 = Vector2(
			box.position.x if port.x < box.get_center().x else box.end.x,
			box.position.y + StatusWindow.HEAD * 0.5
		)
		if box.grow(10.0).has_point(port):
			continue
		var ink: Color = ScreenInk.LIGHT
		if window != _looked:
			ink = UiStyle.PAST if window == _gives else UiStyle.FUTURE
		# Level out of the window's head, then straight to the port.
		var bend: Vector2 = from + Vector2(signf(port.x - from.x) * 26.0, 0.0)
		var path: PackedVector2Array = [from, bend, port]
		draw_polyline(path, Color(0.0, 0.0, 0.0, 0.5), 5.0)
		draw_polyline(path, ink, 2.0)
		draw_rect(Rect2(port - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(port - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), ink)


func _window(role: StatusWindow.Role) -> StatusWindow:
	var window: StatusWindow = StatusWindow.new()
	window.role = role
	add_child(window)
	return window


func _fill(window: StatusWindow, vessel: TimeVessel) -> void:
	window.vessel = vessel


## Where [param window] belongs now; it follows its thing with a little weight.
func _place(window: StatusWindow, delta: float, fresh: bool) -> void:
	if not window.visible or window.vessel == null:
		return
	var extent: Vector2 = window.extent()
	var port: Vector2 = _port_of(window.vessel)
	_ports[window] = port
	var leftward: bool = window == _gives
	var at: Vector2 = Vector2(EDGE if leftward else size.x - EDGE - extent.x, size.y * 0.3)
	if port != Vector2.INF:
		at = Vector2(port.x + APART, port.y - 96.0)
		if leftward:
			at.x = port.x - APART - extent.x
		if at.x < EDGE:
			at.x = port.x + APART
		elif at.x + extent.x > size.x - EDGE:
			at.x = port.x - APART - extent.x
	at.x = clampf(at.x, EDGE, maxf(size.x - EDGE - extent.x, EDGE))
	at.y = clampf(at.y, TOP, maxf(size.y * 0.72 - extent.y, TOP))
	window.position = (at.round() if fresh else window.position.lerp(at, 1.0 - exp(-delta * 16.0)))


## Keeps the windows off each other: the later one gives way, down or up.
func _part() -> void:
	var placed: Array[Rect2] = []
	for window: StatusWindow in [_gives, _takes, _looked]:
		if not window.visible:
			continue
		var box: Rect2 = Rect2(window.position, window.extent())
		for other: Rect2 in placed:
			if not box.grow(6.0).intersects(other):
				continue
			var below: float = other.end.y + 14.0
			if below + box.size.y > size.y - EDGE:
				below = other.position.y - 14.0 - box.size.y
			box.position.y = below
		window.position = box.position.round()
		placed.append(box)


## The port of [param vessel] on screen, or INF when it is out of the picture.
func _port_of(vessel: TimeVessel) -> Vector2:
	if vessel == _tool.wearer:
		return Vector2.INF
	var port: Vector3 = vessel.port_global_position()
	if _camera.is_position_behind(port):
		return Vector2.INF
	var at: Vector2 = _camera.unproject_position(port)
	return at if Rect2(Vector2.ZERO, size).grow(-8.0).has_point(at) else Vector2.INF


func _on_started(_past: Node, _future: Node) -> void:
	_moved_ms = 0
	_gives.jolt()
	_takes.jolt()


func _on_stopped(moved_ms: int, _reason: int) -> void:
	_moved_ms = moved_ms
	_gives.jolt(0.7)
	_takes.jolt(0.7)


func _on_coupling_changed(_past: Node, _future: Node) -> void:
	_moved_ms = 0
