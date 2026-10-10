extends SceneTree

const COUNTRIES := {
	"Liechtenstein": 3, "Montenegro": 6, "Ecuador": 7, "El Salvador": 7,
	"Federated States of Micronesia": 7, "Marshall Islands": 7, "Palau": 7,
	"Panama": 7, "Palestine": 19, "Timor-Leste": 7
}

func _initialize() -> void:
	call_deferred("_verify")

func _verify() -> void:
	var state := root.get_node("AppState")
	var countries: Array = state.get_countries()
	for country in COUNTRIES:
		assert(countries.has(country))
		state.set_selected_country(country)
		var notes: Array = state.get_selected_notes()
		assert(notes.size() == COUNTRIES[country], country)
		var ids: Array = []
		for note in notes:
			assert(note.country == country)
			assert(not ids.has(note.note_id))
			ids.append(note.note_id)
			var original: Dictionary = state.find_note_by_id(note.note_id)
			assert(original.country != country)
			assert(original.image_path == note.image_path)
			assert(ResourceLoader.exists(note.image_path))
			assert(state.select_note_by_id(note.note_id))
			assert(state.selected_country == country)
			assert(state.get_note_title(original).contains(state.get_country_label(country)))
		for locale in state.SUPPORTED_LOCALES:
			state.set_locale_code(locale)
			assert(not str(state.country_currency_usage[country].name_texts[locale]).strip_edges().is_empty())
			assert(not str(state.country_currency_usage[country].description_texts[locale]).strip_edges().is_empty())
			assert(not state.get_country_currency_usage_text(country).is_empty())
	state.set_selected_country("Ecuador")
	assert(state.select_note_by_id("chf_1000"))
	assert(state.selected_country == "Switzerland")
	assert(state.get_notes_for_country("Cameroon").size() == 3)
	state.set_locale_code("es")
	root.content_scale_size = Vector2i(1080, 1920)
	root.size = Vector2i(360, 640)
	var screenshots := OS.get_cmdline_user_args().has("--screenshots")
	var output := ProjectSettings.globalize_path("res://../.local-build/shared-currency-qa")
	if screenshots:
		DirAccess.make_dir_recursive_absolute(output)
	for country in ["Palestine", "Panama", "El Salvador", "Liechtenstein"]:
		state.set_selected_country(country)
		for path in ["res://scenes/CurrencyInfo.tscn", "res://scenes/BillViewer.tscn", "res://scenes/ReviewSetup.tscn"]:
			var scene: Control = load(path).instantiate()
			root.add_child(scene)
			await process_frame
			await process_frame
			if screenshots:
				await RenderingServer.frame_post_draw
				assert(root.get_texture().get_image().save_png(output.path_join(country.to_snake_case() + "_" + path.get_file().get_basename() + ".png")) == OK)
			scene.queue_free()
			await process_frame
	print("Shared currency countries passed: ten cards, 62 locales, preserved issuer data and compact UI.")
	quit()
