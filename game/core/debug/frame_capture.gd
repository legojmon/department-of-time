class_name FrameCapture
extends RefCounted
## Saves what a viewport rendered to a PNG file after a number of frames.
##
## Needs a real display and GPU. Under [code]--headless[/code] nothing is drawn and
## [signal RenderingServer.frame_post_draw] never fires, so [method capture] returns
## [constant Result.NO_RENDERER] at once instead of hanging. Run captures with
## [code]--fixed-fps 60[/code] so frame counts map to fixed amounts of game time.

enum Result { SAVED, NO_RENDERER, READBACK_FAILED, WRITE_FAILED, BAD_PATH }


## True when this process can render frames (it is not running headless).
static func can_render() -> bool:
	return DisplayServer.get_name() != "headless"


## True when [param path] can receive a capture: a [code].png[/code] file given as an absolute
## file-system path or a [code]user://[/code] path. Relative paths are refused because Godot
## changes the working directory to the project folder, where an image would be imported
## and exported as game content; [code]res://[/code] is refused for the same reason.
static func is_valid_output_path(path: String) -> bool:
	return (
		path.get_extension().to_lower() == "png"
		and path.is_absolute_path()
		and not path.begins_with("res://")
	)


## Waits [param frames] process frames, then saves the next frame drawn into [param viewport]
## to [param path] (see [method is_valid_output_path]; folders are created). Coroutine.
static func capture(viewport: Viewport, frames: int, path: String) -> Result:
	if not is_valid_output_path(path):
		return Result.BAD_PATH
	if not can_render():
		return Result.NO_RENDERER
	var tree: SceneTree = viewport.get_tree()
	for _frame: int in maxi(frames, 0):
		await tree.process_frame
	await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	if image == null or image.is_empty():
		return Result.READBACK_FAILED
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return Result.WRITE_FAILED
	if image.save_png(path) != OK:
		return Result.WRITE_FAILED
	return Result.SAVED
