extends Node
## What the level gets when it makes an upgrades menu: a node that passes everything on to the menu that PortTree keeps.
var playerId: String
var teamId: String
var menu: Control
var kept := false
func _ready() -> void:
	var port = get_node("/root/PortTree")
	menu = port.kept_menu(self)
	kept = menu != null
	if not kept: menu = port.new_menu(playerId, teamId, get_parent())
func moveIn() -> void:
	if kept: menu.open()
	else: menu.moveIn()
func moveOut() -> void:
	menu.moveOut()
	queue_free()
func focus() -> void: menu.focus()
func buyUpgrade() -> void: menu.buyUpgrade()
func setFocussedTechPanel(p) -> void: menu.setFocussedTechPanel(p)
func getFocussedTechPanel(): return menu.getFocussedTechPanel()
