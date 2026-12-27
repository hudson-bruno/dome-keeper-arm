class_name PortPlatformFacade extends PlatformFacadeDummy
## Offline platform for the port. Builds on the player's own dummy platform, which reports every DLC
## as owned and the player as online; this reports neither.
func get_username() -> String: return "Player"
func get_username_per_device_id(_device_id: int) -> String: return get_username()
func get_user_id_per_device_id(_device_id: int) -> String: return get_user_id()
func is_online() -> bool: return false
func is_network_available() -> bool: return false
func is_crossplay_enabled() -> bool: return false
func purchased_pioneer_pack() -> bool: return false
func purchased_assessor_booster() -> bool: return false
func purchased_keeper_dlc() -> bool: return false
func openWebPage(_path): pass
func login_to_playfab() -> void: pass
