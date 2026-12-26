class_name PlayFabPartyMultiplayerPeer extends MultiplayerPeerExtension
## Type-only stand-in; every attempt to create or join a session fails.
signal logged(message: String)
signal create_network_failed(error: String)
signal connect_to_network_failed(error: String)
signal create_endpoint_failed(error: String)
func create_with_lobby(_name, _version, _policy) -> void: create_network_failed.emit.call_deferred("offline build")
func join_lobby(_connection_string) -> void: connect_to_network_failed.emit.call_deferred("offline build")
func _get_connection_status() -> MultiplayerPeer.ConnectionStatus: return MultiplayerPeer.CONNECTION_DISCONNECTED
