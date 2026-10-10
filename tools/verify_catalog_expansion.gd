extends SceneTree

const COUNTRIES := {
	"Norway": ["nok_1000", "nok_500", "nok_200"],
	"Sweden": ["sek_1000", "sek_500", "sek_200"],
	"Poland": ["pln_500", "pln_200", "pln_100"],
	"Czech Republic": ["czk_5000", "czk_2000", "czk_1000"],
	"Romania": ["ron_500", "ron_200", "ron_100"]
}

func _initialize() -> void:
	call_deferred("_verify")

func _verify() -> void:
	var state := root.get_node("AppState")
	state.ensure_currency_data_loaded()
	var countries: Array = state.get_countries()
	var ui: Dictionary = state.external_ui_localizations
	for country in COUNTRIES:
		assert(countries.has(country))
		var notes: Array = state.get_notes_for_country(country)
		assert(notes.size() == 3)
		for note in notes:
			assert(COUNTRIES[country].has(note.note_id))
			assert(not str(note.series).is_empty())
			assert(note.recognition.front_reference == note.image_path)
			assert(note.recognition.denomination_tokens.has(note.denomination))
			assert(not note.recognition.text_tokens.is_empty())
			assert(ResourceLoader.exists(note.image_path))
			assert(state.get_note_source_url(note).begins_with("https://"))
			assert(note.review.status == "ready")
			assert(note.review.steps.size() >= 2)
			var ids: Array = []
			var has_no_equipment := false
			for step in note.review.steps:
				assert(not ids.has(step.step_id))
				ids.append(step.step_id)
				assert(["touch", "backlight", "tilt", "visual", "uv"].has(step.method))
				assert(["front", "back", "both"].has(step.side))
				assert(["none", "white_backlight", "external_uv_lamp"].has(step.equipment))
				has_no_equipment = has_no_equipment or step.equipment == "none"
				if step.method == "uv":
					assert(step.equipment == "external_uv_lamp" and step.optional)
			assert(has_no_equipment)
			for locale in state.SUPPORTED_LOCALES:
				state.set_locale_code(locale)
				assert(not str(ui.country_labels[locale][country]).is_empty())
				assert(not str(ui.currency_labels[locale][note.currency]).is_empty())
				assert(not str(note.summary_texts[locale]).is_empty())
				assert(not str(note.watermark_texts[locale]).is_empty())
				assert(note.security_features_texts[locale].size() == note.security_features.size())
				for text in note.security_features_texts[locale]:
					assert(not str(text).strip_edges().is_empty())
				for step in note.review.steps:
					for field in ["title_texts", "instruction_texts", "expected_texts"]:
						assert(not str(step[field][locale]).strip_edges().is_empty())
			assert(state.select_note_by_id(note.note_id))
			assert(state.selected_country == country)
			assert(root.get_node("GuidedReviewSession").begin(state.get_selected_note()))
			assert(not root.get_node("GuidedReviewSession").is_generic_guide)

	state.set_locale_code("es")
	# Match the app's authored canvas while using a compact physical window.
	root.content_scale_size = Vector2i(1080, 1920)
	root.size = Vector2i(360, 640)
	var screenshots := OS.get_cmdline_user_args().has("--screenshots")
	var output := ProjectSettings.globalize_path("res://../.local-build/catalog-qa")
	if screenshots:
		DirAccess.make_dir_recursive_absolute(output)
	for country in COUNTRIES:
		state.set_selected_country(country)
		assert(root.get_node("GuidedReviewSession").begin(state.get_selected_note()))
		for path in ["res://scenes/CountrySelect.tscn", "res://scenes/CurrencyInfo.tscn", "res://scenes/BillViewer.tscn", "res://scenes/ReviewSetup.tscn", "res://scenes/GuidedReview.tscn"]:
			var scene: Control = load(path).instantiate()
			root.add_child(scene)
			await process_frame
			await process_frame
			if screenshots:
				await RenderingServer.frame_post_draw
				var filename: String = country.to_snake_case() + "_" + path.get_file().get_basename() + ".png"
				assert(root.get_texture().get_image().save_png(output.path_join(filename)) == OK)
			scene.queue_free()
			await process_frame
	print("Catalog expansion passed: 15 notes, five countries, 62 locales, release metadata and compact UI.")
	quit()
