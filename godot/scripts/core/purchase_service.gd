extends Node

signal entitlement_changed(ads_removed: bool)
signal purchase_message(message_key: String)
signal purchase_flow_finished
signal product_details_changed
signal billing_ready
signal review_flow_completed
signal review_flow_error(message: String)

const REMOVE_ADS_PRODUCT_ID := "remove_ads"
const PURCHASE_STATE_PATH := "user://purchase_state.cfg"

var _billing_client: BillingClient
var _product_available := false
var _purchases_checked := false
var _purchase_state_confirmed := false
var _purchase_pending := false
var _formatted_price := ""
var _purchase_option_id := ""
var _offer_id := ""
var _ads_removed := false


func _init() -> void:
	_load_cached_entitlement()


func _ready() -> void:
	if not _is_android() or not Engine.has_singleton("GodotGooglePlayBilling"):
		return

	_billing_client = BillingClient.new()
	_billing_client.connected.connect(_on_billing_connected)
	_billing_client.connect_error.connect(_on_billing_connect_error)
	_billing_client.query_product_details_response.connect(_on_product_details_response)
	_billing_client.query_purchases_response.connect(_on_purchases_response)
	_billing_client.on_purchase_updated.connect(_on_purchase_updated)
	_billing_client.acknowledge_purchase_response.connect(_on_acknowledge_response)
	_billing_client.review_flow_completed.connect(review_flow_completed.emit)
	_billing_client.review_flow_error.connect(review_flow_error.emit)
	_billing_client.start_connection()


func is_ads_removed() -> bool:
	return _ads_removed


func can_purchase_remove_ads() -> bool:
	return _is_android() and _product_available and _purchases_checked and not _ads_removed and not _purchase_pending and _billing_client != null and _billing_client.is_ready()


func is_purchase_state_confirmed() -> bool:
	return _purchase_state_confirmed


func has_pending_remove_ads_purchase() -> bool:
	return _purchase_pending


func get_remove_ads_price() -> String:
	return _formatted_price


func purchase_remove_ads() -> void:
	if _ads_removed:
		purchase_message.emit("ads_removed")
		return
	if not can_purchase_remove_ads():
		AnalyticsService.track("remove_ads_purchase_result", {"status": "unavailable"})
		purchase_message.emit("purchase_unavailable")
		return
	var result: Dictionary = _billing_client.purchase(REMOVE_ADS_PRODUCT_ID, _purchase_option_id, _offer_id)
	if int(result.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		AnalyticsService.track("remove_ads_purchase_result", {"status": "launch_failed"})
		purchase_message.emit("purchase_failed")
	else:
		AnalyticsService.track("remove_ads_purchase_result", {"status": "launched"})


func request_in_app_review() -> void:
	if _billing_client != null and _billing_client.is_ready():
		_billing_client.request_in_app_review()


func can_request_in_app_review() -> bool:
	return _is_android() and _billing_client != null and _billing_client.is_ready()


func _on_billing_connected() -> void:
	_purchases_checked = false
	_purchase_state_confirmed = false
	product_details_changed.emit()
	billing_ready.emit()
	_billing_client.query_product_details(
		PackedStringArray([REMOVE_ADS_PRODUCT_ID]),
		BillingClient.ProductType.INAPP
	)
	_billing_client.query_purchases(BillingClient.ProductType.INAPP)


func _on_billing_connect_error(_response_code: int, _debug_message: String) -> void:
	# Keep the cached entitlement during temporary Play Store/network failures.
	_product_available = false
	_purchases_checked = false
	_purchase_state_confirmed = false
	_formatted_price = ""
	_purchase_option_id = ""
	_offer_id = ""
	product_details_changed.emit()


func _on_product_details_response(response: Dictionary) -> void:
	_product_available = false
	_formatted_price = ""
	_purchase_option_id = ""
	_offer_id = ""
	if int(response.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		product_details_changed.emit()
		return
	for raw_product in response.get("product_details", []) as Array:
		if not raw_product is Dictionary:
			continue
		var product := raw_product as Dictionary
		if str(product.get("product_id", "")) != REMOVE_ADS_PRODUCT_ID:
			continue
		# Legacy one-time products can be purchased without an offer list.
		_product_available = true
		var offers: Variant = product.get("one_time_purchase_offer_details_list", [])
		if not offers is Array or (offers as Array).is_empty():
			break
		var offer: Variant = null
		for candidate in offers as Array:
			if not candidate is Dictionary:
				continue
			var candidate_offer_id: Variant = (candidate as Dictionary).get("offer_id", null)
			if candidate_offer_id == null or str(candidate_offer_id).is_empty():
				offer = candidate
				break
		if not offer is Dictionary:
			break
		_formatted_price = str((offer as Dictionary).get("formatted_price", "")).strip_edges()
		var raw_purchase_option: Variant = (offer as Dictionary).get("purchase_option_id", null)
		var raw_offer_id: Variant = (offer as Dictionary).get("offer_id", null)
		_purchase_option_id = str(raw_purchase_option) if raw_purchase_option != null else ""
		_offer_id = str(raw_offer_id) if raw_offer_id != null else ""
		break
	product_details_changed.emit()


func _on_purchases_response(response: Dictionary) -> void:
	if int(response.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		# A temporary query failure must not permanently hide a valid Play offer.
		# Keep the cached entitlement until Play can confirm it on a later query.
		_purchases_checked = true
		_purchase_state_confirmed = false
		product_details_changed.emit()
		return
	var has_owned_purchase := false
	var has_pending_purchase := false
	for purchase in response.get("purchases", []) as Array:
		if not (purchase as Dictionary).get("product_ids", []).has(REMOVE_ADS_PRODUCT_ID):
			continue
		var purchase_state := int((purchase as Dictionary).get("purchase_state", -1))
		if purchase_state == BillingClient.PurchaseState.PURCHASED:
			has_owned_purchase = true
		elif purchase_state == BillingClient.PurchaseState.PENDING:
			has_pending_purchase = true
	_set_ads_removed(has_owned_purchase)
	_purchase_pending = has_pending_purchase
	_purchases_checked = true
	_purchase_state_confirmed = true
	for purchase in response.get("purchases", []) as Array:
		_process_purchase(purchase)
	product_details_changed.emit()


func _on_purchase_updated(response: Dictionary) -> void:
	var response_code := int(response.get("response_code", -1))
	if response_code != BillingClient.BillingResponseCode.OK:
		if response_code != BillingClient.BillingResponseCode.USER_CANCELED:
			AnalyticsService.track("remove_ads_purchase_result", {"status": "failed"})
			purchase_message.emit("purchase_failed")
		else:
			AnalyticsService.track("remove_ads_purchase_result", {"status": "cancelled"})
		purchase_flow_finished.emit()
		return
	for purchase in response.get("purchases", []) as Array:
		if (purchase as Dictionary).get("product_ids", []).has(REMOVE_ADS_PRODUCT_ID):
			var purchased := int((purchase as Dictionary).get("purchase_state", -1)) == BillingClient.PurchaseState.PURCHASED
			AnalyticsService.track("remove_ads_purchase_result", {"status": "purchased" if purchased else "pending"})
		_process_purchase(purchase)
	purchase_flow_finished.emit()


func _process_purchase(purchase: Dictionary) -> void:
	var product_ids: Array = purchase.get("product_ids", [])
	if not product_ids.has(REMOVE_ADS_PRODUCT_ID):
		return
	if int(purchase.get("purchase_state", -1)) != BillingClient.PurchaseState.PURCHASED:
		_purchase_pending = int(purchase.get("purchase_state", -1)) == BillingClient.PurchaseState.PENDING
		purchase_message.emit("purchase_pending")
		return

	_purchase_pending = false
	_set_ads_removed(true)
	if not bool(purchase.get("is_acknowledged", false)):
		_billing_client.acknowledge_purchase(str(purchase.get("purchase_token", "")))
	purchase_message.emit("ads_removed")


func _on_acknowledge_response(response: Dictionary) -> void:
	if int(response.get("response_code", -1)) != BillingClient.BillingResponseCode.OK:
		push_warning("Google Play Billing: could not acknowledge remove_ads purchase")


func _set_ads_removed(value: bool) -> void:
	if _ads_removed == value:
		return
	_ads_removed = value
	_save_cached_entitlement()
	entitlement_changed.emit(_ads_removed)


func _load_cached_entitlement() -> void:
	var config := ConfigFile.new()
	if config.load(PURCHASE_STATE_PATH) == OK:
		_ads_removed = bool(config.get_value("purchase", "remove_ads", false))


func _save_cached_entitlement() -> void:
	var config := ConfigFile.new()
	config.set_value("purchase", "remove_ads", _ads_removed)
	config.save(PURCHASE_STATE_PATH)


func _is_android() -> bool:
	return OS.has_feature("android") or OS.has_feature("Android")
