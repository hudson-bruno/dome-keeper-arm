"""Three small places in the game's own SaveGame, so that stubs/PortSave.gd can take the finished values and write them on another core of the processor."""
from script_edits import Script

PATH = "res://game/SaveGame.gdc"

def make(read):
    s = Script(read(PATH))
    s.replace("#14:f1a9ef91846dc482", 'call("port_open", saveFile) as FileAccess', "_saveGame") # opens the file
    s.replace("#10:ed824a39d421ace1", 'call("port_upgrades")', "_saveGame") # the upgrades as text
    s.before("#9:50fb31e9930b38a7", 'if call("port_later", f, saveData): return OK', "_saveGame") # all values as text
    return {PATH: s.data()}
