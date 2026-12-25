class_name StatusWindows
extends Control
## Places the status windows in the picture: one for what is aimed at, one for each chosen
## side of a transfer. Each stands beside its thing with a line to the port, the giving side
## to the left of it and the taking side to the right; a thing out of sight keeps its window
## at that edge of the picture. With one side left empty, the wearer stands in.

const EDGE: float = 44.0
## Gap between a port and the window beside it.
const APART: float = 104.0
## The order line and the T-01 keep the corners they are in.
const TOP: float = 132.0
## Half the width of the middle of the picture, which stays free for the sight and its thing.
const MIDDLE: float = 210.0

var _tool: T01Tool
var _camera: Camera3D
var _probed: TimeVessel
var _quiet: bool = false
var _looked: StatusWindow
var _gives: StatusWindow
var _takes: StatusWindow
var _ports: Dictionary[StatusWindow, Vector2] = {}
## Where each window is heading.
var _goals: Dictionary[StatusWindow, Rect2] = {}
var _moved_ms: int = 0
var _clock: float = 0.0
var _gives_left: bool = true
var _gives_left_known: bool = false
## How the view has just turned, which the windows follow late.
var _facing: Vector3 = Vector3.FORWARD
var _sway: Vector2 = Vector2.ZERO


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
	_clock += delta
	_gives.running = not idle
	_takes.running = not idle
	_follow_view(delta)
	for window: StatusWindow in [_gives, _takes, _looked]:
		var was: float = window.power
		_place(window, delta, was <= 0.0)
		window.advance(delta)
	_part()
	queue_redraw()


## The line from each window to the port of its thing; time runs along it as beads.
func _draw() -> void:
	for window: StatusWindow in _ports:
		if not window.visible or window.power < 0.6:
			continue
		var port: Vector2 = _ports[window]
		if port == Vector2.INF:
			continue
		var box: Rect2 = Rect2(window.position, window.extent)
		if box.grow(14.0).has_point(port):
			continue
		var side: float = 0.0 if port.x < box.get_center().x else 1.0
		var from: Vector2 = window.edge(Vector2(side, 42.0 / window.extent.y))
		var ink: Color = window.hue
		var toward: Vector2 = (port - from).normalized()
		var to: Vector2 = port - toward * 11.0
		draw_line(from, to, Color(0.0, 0.0, 0.0, 0.45), 6.0, true)
		draw_line(from, to, Color(ink, 0.22), 7.0, true)
		draw_line(from, to, ink, 2.0, true)
		draw_arc(port, 11.0, 0.0, TAU, 28, Color(0.0, 0.0, 0.0, 0.45), 6.0, true)
		draw_arc(port, 11.0, 0.0, TAU, 28, ink, 2.5, true)
		draw_circle(port, 3.0, ink, true, -1.0, true)
		if window.running:
			var long: float = from.distance_to(to)
			var pace: float = fposmod(_clock * (300.0 if window == _takes else -300.0), 34.0)
			while pace < long:
				draw_circle(from + toward * pace, 4.0, Color.WHITE, true, -1.0, true)
				pace += 34.0


## The windows hang a little behind the head: a turn of the view swings them.
func _follow_view(delta: float) -> void:
	var facing: Vector3 = -_camera.global_basis.z
	var side: float = (facing - _facing).dot(_camera.global_basis.x)
	var rise: float = (facing - _facing).dot(_camera.global_basis.y)
	_facing = facing
	var reduced: bool = Settings.get_bool(&"interface", &"reduced_motion")
	var pull: Vector2 = Vector2.ZERO if reduced else Vector2(side, rise) * 2.2
	_sway = (_sway + pull).limit_length(0.22) * exp(-delta * 7.0)


func _window(role: StatusWindow.Role) -> StatusWindow:
	var window: StatusWindow = StatusWindow.new()
	window.role = role
	add_child(window)
	return window


func _fill(window: StatusWindow, vessel: TimeVessel) -> void:
	window.vessel = vessel


## Where [param window] belongs now; it follows its thing with a little weight.
func _place(window: StatusWindow, delta: float, fresh: bool) -> void:
	if window.vessel == null:
		return
	var extent: Vector2 = window.extent
	var port: Vector2 = _port_of(window.vessel)
	_ports[window] = port
	var leftward: bool = _goes_left(window, port)
	var at: Vector2 = Vector2(EDGE if leftward else size.x - EDGE - extent.x, size.y * 0.3)
	at = _within(at, extent)
	if port != Vector2.INF:
		# On the other side when another window has the place.
		at = _beside(port, extent, leftward)
		if not _is_free(window, at, extent):
			var other: Vector2 = _beside(port, extent, not leftward)
			if _is_free(window, other, extent):
				at = other
		at = _within(at, extent)
	_goals[window] = Rect2(at, extent)
	window.position = (at.round() if fresh else window.position.lerp(at, 1.0 - exp(-delta * 16.0)))
	# It turns its face to the middle of the picture, as if hung on a sphere around the head.
	var out: Vector2 = (window.position + extent * 0.5 - size * 0.5) / size
	window.lean = Vector2(-out.x * 0.62, out.y * 0.34) + Vector2(_sway.x, -_sway.y)


## The thing further to the left in the picture has its window on the left, so the lines of
## two chosen things never cross. Alone, the giving side has the left.
func _goes_left(window: StatusWindow, port: Vector2) -> bool:
	var other: StatusWindow = _takes if window == _gives else _gives
	if window == _looked or other.vessel == null or port == Vector2.INF:
		return window == _gives
	var there: Vector2 = _port_of(other.vessel)
	if there == Vector2.INF:
		return _goals.has(other) and _goals[other].position.x > size.x * 0.5
	# The giving side has to be clearly past the other before the two change places.
	var gap: float = _port_of(_gives.vessel).x - _port_of(_takes.vessel).x
	if absf(gap) > 60.0 or not _gives_left_known:
		_gives_left = gap < 0.0
		_gives_left_known = true
	return _gives_left == (window == _gives)


## Whether [param window] fits at [param at] beside the windows placed before it.
func _is_free(window: StatusWindow, at: Vector2, extent: Vector2) -> bool:
	var box: Rect2 = Rect2(_within(at, extent), extent).grow(10.0)
	for other: StatusWindow in [_gives, _takes, _looked]:
		if other == window:
			break
		if other.vessel != null and _goals.has(other) and box.intersects(_goals[other]):
			return false
	return true


## The place left or right of [param port]: above its level, clear of the tool and of the
## middle of the picture. Without room at the side it goes right over the port.
func _beside(port: Vector2, extent: Vector2, left: bool) -> Vector2:
	var at: Vector2 = Vector2(maxf(port.x + APART, size.x * 0.5 + MIDDLE), 0.0)
	if left:
		at.x = minf(port.x - APART, size.x * 0.5 - MIDDLE) - extent.x
	at.y = port.y - extent.y * 0.8
	at = _within(at, extent)
	if Rect2(at, extent).grow(30.0).has_point(port):
		at.y = port.y - extent.y - 46.0
	return at


func _within(at: Vector2, extent: Vector2) -> Vector2:
	return Vector2(
		clampf(at.x, EDGE, maxf(size.x - EDGE - extent.x, EDGE)),
		clampf(at.y, TOP, maxf(size.y * 0.66 - extent.y, TOP))
	)


## Keeps the windows off each other: the later one gives way, down or up.
func _part() -> void:
	var placed: Array[Rect2] = []
	for window: StatusWindow in [_gives, _takes, _looked]:
		if not window.visible:
			continue
		var box: Rect2 = Rect2(window.position, window.extent)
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
	_gives_left_known = false
