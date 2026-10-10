extends SceneTree


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var state := root.get_node("AppState")
	state.set_locale_code("fr")
	var countries: Array = state.get_countries()
	var canonical: Array = state.get_notes_for_country("Gabon")
	assert(canonical.size() == 3)
	for country in state.CEMAC_COUNTRIES:
		assert(countries.has(country), "Missing CEMAC country: " + country)
		state.set_selected_country(country)
		var notes: Array = state.get_selected_notes()
		assert(notes.size() == 3)
		for index in notes.size():
			var note: Dictionary = notes[index]
			assert(note.country == country)
			assert(note.currency == "xaf")
			assert(note.note_id == canonical[index].note_id)
			assert(note.image_path == canonical[index].image_path)
			assert(ResourceLoader.exists(note.image_path))
			assert(not state.get_note_source_url(note).is_empty())
			assert(not state.get_note_review_steps(note).is_empty())
			assert(state.select_note_by_id(note.note_id))
			assert(state.selected_country == country)
			assert(state.get_selected_note().note_id == note.note_id)
			assert(state.get_note_title(state.get_selected_note()).contains(state.get_country_label(country)))
			assert(state.get_note_title(state.find_note_by_id(note.note_id)).contains(state.get_country_label(country)))
	assert(state.get_country_label("Cameroon") == "Cameroun")
	state.set_locale_code("es")
	assert(state.get_country_label("Cameroon") == "Camerún")
	assert(state.get_country_label("Republic of the Congo") != state.get_country_label("Democratic Republic of the Congo"))
	assert(state.select_note_by_id("cdf_20000"))
	assert(state.selected_country == "Democratic Republic of the Congo")
	# Alias projections must never mutate the canonical catalog.
	assert(state.find_note_by_id("xaf_10000").country == "Gabon")
	root.content_scale_size = Vector2i(360, 640)
	root.size = Vector2i(360, 640)
	for path in ["res://scenes/CountrySelect.tscn", "res://scenes/CurrencyInfo.tscn", "res://scenes/BillViewer.tscn", "res://scenes/ReviewSetup.tscn"]:
		state.set_selected_country("Cameroon")
		var scene: Control = load(path).instantiate()
		root.add_child(scene)
		await process_frame
		await process_frame
		assert(not scene.find_children("*", "Label", true, false).is_empty())
		scene.queue_free()
		await process_frame
	print("CEMAC verification passed: six countries, shared IDs/art, selection, labels and compact UI.")
	quit()
