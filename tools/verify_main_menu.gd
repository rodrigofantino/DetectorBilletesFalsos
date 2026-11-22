extends SceneTree

const MENU_PATH := "res://scenes/MainMenu.tscn"
const VIEWPORT_SIZES := [Vector2i(720, 1280), Vector2i(1080, 1920), Vector2i(1600, 2560)]
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var menu_scene := load(MENU_PATH) as PackedScene
	var app_state := root.get_node("AppState")
	var original_locale: String = app_state.current_locale
	var take_screenshots := OS.get_cmdline_user_args().has("--screenshots")
	var output := ProjectSettings.globalize_path("res://../exports/menu_layout_review")
	if take_screenshots:
		DirAccess.make_dir_recursive_absolute(output)
	var cases := 0
	for viewport_size in VIEWPORT_SIZES:
		for locale in app_state.SUPPORTED_LOCALES:
			app_state.set_locale_code(locale)
			var viewport := SubViewport.new()
			viewport.size = viewport_size
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			root.add_child(viewport)
			var menu := menu_scene.instantiate()
			viewport.add_child(menu)
			if not menu.has_method("_apply_responsive_layout"):
				push_error("Main menu script failed to load")
				quit(1)
				return
			for frame in range(8):
				await process_frame
			var currency: Button = menu.get_node("%CurrencyButton")
			var library: Button = menu.get_node("%LibraryButton")
			var content: VBoxContainer = menu.get_node("%MenuContent")
			_check(currency.get_parent() == content, "Currency button must occupy the full-width slot")
			_check(library.get_parent() == menu.get_node("%ExploreGrid"), "Library button must occupy the former currency slot")
			_check(is_equal_approx(currency.size.x, content.size.x), "Currency button must use the full content width")
			_check(library.size.x < currency.size.x, "Library button must use the smaller slot")
			_check(menu.get_node("%RemoveAdsButton").get_index() < currency.get_index(), "Remove ads placement changed")
			_check(_has_handler(currency, "_open_countries"), "Currency navigation changed")
			_check(_has_handler(library, "_open_review_library"), "Library navigation changed")
			for button in [currency, library]:
				_check_text_fit(button, "%s %s %s" % [locale, viewport_size, button.name])
			# Responsive recomputation must not restore an oversized font when the
			# button's final dimensions stay unchanged (and resized is not emitted).
			menu._apply_responsive_layout()
			for frame in range(3):
				await process_frame
			_check_text_fit(library, "%s %s after layout refresh" % [locale, viewport_size])
			if take_screenshots and locale in ["en", "es"] and viewport_size.x == 1080:
				await RenderingServer.frame_post_draw
				viewport.get_texture().get_image().save_png(output.path_join("menu_%s.png" % locale))
			viewport.queue_free()
			await process_frame
			cases += 1
	app_state.set_locale_code(original_locale)
	if _failures.is_empty():
		print("PASS: %d main-menu cases; slots, navigation, complete text and responsive refit." % cases)
	else:
		for failure in _failures:
			push_error(failure)
	quit(0 if _failures.is_empty() else 1)


func _has_handler(button: Button, method: String) -> bool:
	for connection in button.pressed.get_connections():
		if connection["callable"].get_method() == method:
			return true
	return false


func _check_text_fit(button: Button, context: String) -> void:
	var font := button.get_theme_font("font")
	var text_size := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, button.get_theme_font_size("font_size"))
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state)
		var available := button.size - style.get_minimum_size()
		_check(text_size.x <= available.x, "%s: %s text width %s exceeds %s" % [context, state, text_size.x, available.x])
		_check(text_size.y <= available.y, "%s: %s text height %s exceeds %s" % [context, state, text_size.y, available.y])
	_check(not button.text.is_empty(), "%s: empty text" % context)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
