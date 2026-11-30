extends Node

const MainFixture = preload("res://tests/main_without_persistence.gd")
var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func frames() -> void:
	for i in 12:
		await get_tree().process_frame


func _ready() -> void:
	call_deferred("run")


func run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1080, 2340)
	vp.size_2d_override = Vector2i(720, 1560)
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var main := MainFixture.new()
	vp.add_child(main)
	await frames()
	main.show_menu()
	var about_tile: Button
	for button: Button in main.menu.find_children("*", "Button", true, false):
		for label: Label in button.find_children("*", "Label", true, false):
			check(label.text != "КАК ИГРАТЬ", "The menu no longer advertises the old help page")
			if label.text == "О НАС":
				about_tile = button
	check(about_tile != null, "The menu has an About tile")
	if about_tile != null:
		about_tile.pressed.emit()
	await frames()
	check(main.how.visible and not main.menu.visible, "The menu opens About")
	var github: Button = main.how.find_child("GitHubLink", true, false)
	var rustore: Button = main.how.find_child("RuStoreLink", true, false)
	github.pressed.emit()
	rustore.pressed.emit()
	check(main.opened_urls == [main.GITHUB_URL, main.RUSTORE_URL], "Both link buttons dispatch the exact project URLs")
	var notes: ScrollContainer = main.how.find_child("UpdateNotes", true, false)
	check(notes.get_child(0).get_child_count() == main.UPDATE_NOTES.size(), "All current update notes are included")
	for height in [1560, 1280]:
		vp.size_2d_override = Vector2i(720, height)
		for banner in [0.0, 130.0]:
			main.how.offset_top = banner
			await frames()
			var back: Button = main.how.find_child("AboutBack", true, false)
			check(back.get_global_rect().end.y <= height and github.get_global_rect().position.y >= banner,
				"Links and Back stay inside the screen and below the banner")
			check(notes.size.y > 150, "Update notes keep a usable scrolling area")
			if "--shots" in OS.get_cmdline_user_args():
				await RenderingServer.frame_post_draw
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
				vp.get_texture().get_image().save_png("res://shots/about_%d_%d.png" % [height, int(banner)])
	main._on_back()
	check(not main.how.visible and main.menu.visible, "Android Back returns from About to the menu")
	vp.queue_free()
	await get_tree().process_frame
	print("[about] menu, links, update notes, phone layouts, banner, Back: ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(1 if failures else 0)
