class_name SupabaseClient
extends Node
## Client-side Supabase Auth & Data API wrapper.
## Never stores or uses service_role keys on the Android client.

signal auth_succeeded(session: Dictionary)
signal auth_failed(error_message: String)
signal signed_out
signal request_completed(tag: String, status_code: int, payload: Variant)

@export var supabase_url: String = ""
@export var publishable_key: String = ""

var access_token: String = ""
var refresh_token: String = ""
var user_id: String = ""


func configure(url: String, key: String) -> void:
	supabase_url = url.trim_suffix("/")
	publishable_key = key


func is_configured() -> bool:
	return not supabase_url.is_empty() and not publishable_key.is_empty()


func is_authenticated() -> bool:
	return not access_token.is_empty() and not user_id.is_empty()


func sign_up_email(email: String, password: String) -> Error:
	return _send_auth_request("/auth/v1/signup", {
		"email": email,
		"password": password,
	}, "auth_signup")


func sign_in_email(email: String, password: String) -> Error:
	return _send_auth_request("/auth/v1/token?grant_type=password", {
		"email": email,
		"password": password,
	}, "auth_signin")


func sign_out() -> void:
	access_token = ""
	refresh_token = ""
	user_id = ""
	PlayerManager.clear_local_profile()
	signed_out.emit()


func _send_auth_request(endpoint: String, body: Dictionary, tag: String) -> Error:
	if not is_configured():
		auth_failed.emit("Supabase client is not configured.")
		return ERR_UNCONFIGURED

	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(_on_http_completed.bind(http, tag))

	var headers := PackedStringArray([
		"Content-Type: application/json",
		"apikey: %s" % publishable_key,
	])
	return http.request(supabase_url + endpoint, headers, HTTPClient.METHOD_POST, JSON.stringify(body))


func _on_http_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray, http: HTTPRequest, tag: String) -> void:
	http.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS:
		auth_failed.emit("Network request failed (%d)." % result)
		return

	var text := body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if tag.begins_with("auth_"):
		if response_code >= 200 and response_code < 300 and parsed is Dictionary:
			var dict := parsed as Dictionary
			access_token = str(dict.get("access_token", ""))
			refresh_token = str(dict.get("refresh_token", ""))
			var user_dict: Variant = dict.get("user", {})
			if user_dict is Dictionary:
				user_id = str((user_dict as Dictionary).get("id", ""))
			auth_succeeded.emit(dict)
		else:
			auth_failed.emit("Authentication failed (HTTP %d)." % response_code)

	request_completed.emit(tag, response_code, parsed)
