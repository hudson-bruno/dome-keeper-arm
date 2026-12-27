"""Small edits in the game's level and key hints, so that stubs/hy320/PortHints.gd can keep the hints instead of building them at each use."""
from script_edits import Script

def make(read):
    out = {}
    def edit(path, *changes):
        s = Script(read(path))
        for old, new, func in changes: s.replace(old, new, func)
        out[path] = s.data()
    edit("res://stages/level/LevelStage.gdc", # for each of the two: where the hints are built, and where they are shown
         ("#8:2a2c0812d3e430c6", 'get_node("/root/PortHints").battle(keeper, i.domeId)', "startBattleInput"),
         ("#12:815fd0bd36354077", "if not i.popup.get_parent(): Level.stage.showPopup(i.popup, keeper)", "startBattleInput"),
         ("#8:61d08797d1d4abc4", 'get_node("/root/PortHints").station(keeper)', "startStationInput"),
         ("#8:00ef66869b299312", "if not i.popup.get_parent(): showPopup(i.popup, keeper)", "startStationInput"))
    for name in ("BattlePopup", "StationPopup"): # what happens to them after they have moved out
        edit(f"res://stages/level/{name}.gdc", ("#1:c0db4ffc79d6b374", '"hide" if has_meta("port_first") else "queue_free"', "moveOut"))
    return out
