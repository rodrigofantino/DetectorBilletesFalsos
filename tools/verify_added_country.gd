extends SceneTree

func _initialize() -> void:
	call_deferred("_verify")

func _verify() -> void:
	var args := OS.get_cmdline_user_args()
	assert(args.size() >= 4, "Pass country and its three note IDs after --")
	var country: String = args[0]
	var state := root.get_node("AppState")
	assert(state.get_countries().has(country))
	state.set_selected_country(country)
	var notes: Array = state.get_selected_notes()
	assert(notes.size() == 3)
	for note in notes:
		assert(args.slice(1, 4).has(note.note_id))
		assert(not str(note.series).is_empty())
		assert(ResourceLoader.exists(note.image_path))
		assert(note.recognition.front_reference == note.image_path)
		assert(note.recognition.denomination_tokens.has(note.denomination))
		assert(not note.recognition.text_tokens.is_empty())
		var source_url: String = state.get_note_source_url(note)
		assert(source_url.begins_with("https://") or source_url.begins_with("http://"))
		assert(note.review.status == "ready" and note.review.steps.size() >= 2)
		for locale in state.SUPPORTED_LOCALES:
			state.set_locale_code(locale)
			assert(not state.t("open_official_source").strip_edges().is_empty())
			assert(not str(state.external_ui_localizations.country_labels[locale][country]).strip_edges().is_empty())
			assert(not str(state.external_ui_localizations.currency_labels[locale][note.currency]).strip_edges().is_empty())
			for field in ["summary_texts", "watermark_texts"]:
				assert(not str(note[field][locale]).strip_edges().is_empty())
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
	root.content_scale_size = Vector2i(1080, 1920)
	root.size = Vector2i(360, 640)
	var screenshots := args.has("--screenshots")
	var output := ProjectSettings.globalize_path("res://../.local-build/country-qa")
	if screenshots:
		DirAccess.make_dir_recursive_absolute(output)
	for note in notes:
		assert(state.select_note_by_id(note.note_id))
		var viewer: Control = load("res://scenes/BillViewer.tscn").instantiate()
		root.add_child(viewer)
		await process_frame
		await process_frame
		assert(viewer.get("_root").size.x <= root.get_visible_rect().size.x, "Viewer exceeds viewport width")
		if screenshots:
			await RenderingServer.frame_post_draw
			assert(root.get_texture().get_image().save_png(output.path_join(str(note.note_id) + "_BillViewer.png")) == OK)
		viewer.queue_free()
		await process_frame
	for path in ["res://scenes/CountrySelect.tscn", "res://scenes/CurrencyInfo.tscn", "res://scenes/BillViewer.tscn", "res://scenes/ReviewSetup.tscn", "res://scenes/GuidedReview.tscn"]:
		var scene: Control = load(path).instantiate()
		root.add_child(scene)
		await process_frame
		await process_frame
		if screenshots:
			await RenderingServer.frame_post_draw
			assert(root.get_texture().get_image().save_png(output.path_join(country.to_snake_case() + "_" + path.get_file().get_basename() + ".png")) == OK)
		scene.queue_free()
		await process_frame
	print("Country verified: %s, three complete notes, 62 locales, guided review and compact UI." % country)
	quit()
