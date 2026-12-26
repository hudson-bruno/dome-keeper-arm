extends Node
## Offline stand-in for the PlayFabServices GDExtension singleton. Never logged in, never uses the network.

enum AccessPolicy { LOBBY_PUBLIC, LOBBY_FRIENDS, LOBBY_PRIVATE }

signal logged(message: String)
signal logged_in
signal login_failed(message: String)
signal lobby_created(lobby)
signal lobbies_found(count: int)
signal find_lobbies_failed(error: String)
signal join_lobby_failed(error: String)
signal local_endpoint_disconnected
signal cloud_script_response(function_name: String, result: Dictionary)
signal leaderboard_loaded(result: Dictionary)
signal leaderboard_around_entity_loaded(result: Dictionary)
signal load_leaderboard_failed(error: String)
signal score_submitted(result: Dictionary)
signal score_submission_failed

const OFFLINE := "offline build"

func is_initialized() -> bool: return false
func is_initializing() -> bool: return false
func set_port(_port: int) -> void: pass
func login_with_custom_id(_id: String, _title: String, _name: String) -> void: login_failed.emit.call_deferred(OFFLINE)
func login_with_steam(_ticket, _title: String, _name: String) -> void: login_failed.emit.call_deferred(OFFLINE)
func get_entity_id() -> String: return ""
func get_entity_type() -> String: return ""
func get_entity_token() -> String: return ""
func get_platform_user_token() -> String: return ""
func get_local_statistics() -> Dictionary: return {}
func update_recent_player(_id) -> void: pass
func find_lobbies() -> void: find_lobbies_failed.emit.call_deferred(OFFLINE)
func get_lobby_search_results(_i: int) -> Dictionary: return {}
func get_leaderboard(_name, _from = 0, _count = 0, _version = -1) -> void: load_leaderboard_failed.emit.call_deferred(OFFLINE)
func get_leaderboard_around(_name, _count = 0, _version = -1) -> void: pass
func submit_score(_name, _scores, _metadata = "") -> void: score_submission_failed.emit.call_deferred()
func execute_cloud_script(function_name: String, _args = {}) -> void:
	cloud_script_response.emit.call_deferred(function_name, {"error": true, "network_error": true})
