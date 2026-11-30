extends Node

# Graphical UI review: renders the menu and garage at a phone resolution
# (1080x2340, UI authored at 720x1560) into godot/shots/ui_*.png.
# Uses the persistence-free fixture, so the player's save is never touched.
const MainFixture = preload("res://tests/main_without_persistence.gd")
const PHONE := Vector2i(1080, 2340)

var _vp: SubViewport
var main


func _ready() -> void:
	call_deferred("run")


func run() -> void:
	_vp = SubViewport.new()
	_vp.size = PHONE
	_vp.size_2d_override = Vector2i(720, 1560)
	_vp.size_2d_override_stretch = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	main = MainFixture.new()
	_vp.add_child(main)
	await _frames(20)
	main.coins = 900
	main.best = 4820
	main.owned = [0]
	main.selected = 0
	main.show_menu()
	await _wait(1.2)
	await _shot("ui_menu")
	var buttons := _buttons(main.menu)
	print("[ui] menu buttons: ", buttons.size())
	if not buttons.is_empty():
		var play: Button = main.menu.find_child("PlayButton", true, false)
		play.button_down.emit()
		await _wait(0.07)
		await _shot("ui_menu_press")
		play.button_up.emit()
		await _wait(0.5)

	main.show_garage()
	main._select_garage_slot(1)
	await _wait(0.8)
	await _shot("ui_garage")
	print("[ui] garage stage height: ", main.g_stage.size.y, " garage height: ", main.garage.size.y)
	var heights := {}
	for i in Cars.LIST.size():
		main._select_garage_slot(i)
		await _frames(3)
		heights[main.g_stage.size.y] = true
		var parts := []
		for child in main.g_stage.get_parent().get_children():
			parts.append(int((child as Control).size.y))
		print("[ui] car ", i, " sections ", parts)
	print("[ui] stage heights across cars: ", heights.keys())
	main.garage.offset_top = 130.0
	await _frames(4)
	var bottom: Control = main.g_action.get_parent().get_parent()
	print("[ui] with a 130px banner: stage ", main.g_stage.size.y, " actions bottom ",
		bottom.get_global_rect().end.y, " / ", main.garage.get_global_rect().end.y)
	await _shot("ui_garage_banner")
	main.garage.offset_top = 0.0
	await _frames(4)
	main.coins = 100
	main._select_garage_slot(6)
	await _wait(0.6)
	await _shot("ui_garage_locked")
	main._show_garage_ability()
	await _wait(1.5)
	await _shot("ui_garage_ability")
	main._close_garage_overlay()
	main._show_settings(false)
	await _wait(0.5)
	await _shot("ui_settings")
	main.show_challenges()
	await _wait(0.6)
	await _shot("ui_challenges")
	await _icon_sheet()
	get_tree().quit()


# Every vector icon at menu sizes over a plain backdrop (shots/ui_icons.png).
func _icon_sheet() -> void:
	var sheet := ColorRect.new()
	sheet.color = Color("#13161a")
	sheet.size = Vector2(720, 1560)
	var layer := CanvasLayer.new()
	layer.layer = 100
	_vp.add_child(layer)
	layer.add_child(sheet)
	var kinds := ["play", "play_ring", "pause", "back", "previous", "next", "swipe", "grid",
		"trophy", "garage", "gear", "info", "help", "flag", "bolt", "coin"]
	for i in kinds.size():
		var at := Vector2(30 + (i % 4) * 170, 40 + floori(i / 4.0) * 170)
		var glyph := UiKit.Glyph.new(kinds[i], Color("#f3f1ec"), 64)
		glyph.position = at
		glyph.size = Vector2(64, 64)
		sheet.add_child(glyph)
		var badge := UiKit.Badge.new(kinds[i], Color("#f2b134"), 58)
		badge.position = at + Vector2(78, 4)
		badge.size = Vector2(58, 58)
		sheet.add_child(badge)
	await _frames(2)
	await _shot("ui_icons")
	layer.queue_free()


func _buttons(root: Node) -> Array:
	var found := []
	for child in root.find_children("*", "Button", true, false):
		if (child as Button).is_visible_in_tree():
			found.append(child)
	return found


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := _vp.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	image.save_png("res://shots/%s.png" % shot_name)
	print("[shot] ", shot_name, " ", image.get_size())
