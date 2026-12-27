"""--lean-monsters: the same step of every monster with less work. Values that did not change are not sent again, a node is not looked up again and again,
and "are we the host" is asked once a step for all of them (stubs/PortHost.gd). Order, numbers and random draws stay as they are."""
from script_edits import Script

BASE = "res://content/monster/"
WALKERS = {"walker/Walker": 1, "mucker/Mucker": 1, "driller/Driller": 1, "rockman/Rockman": 1, "tormentor/Tormentor": 1}  # kinds that compare their place with the dome's edge at every step
SPEED = ("walker/Walker", "mucker/Mucker", "driller/Driller", "rockman/Rockman", "tormentor/Tormentor", "bigtick/BigTick", "tick/Tick", "stag/Stag")
SPRITE = {"stingray/Stingray": 5, "flyer/Flyer": 2, "tormentor/Tormentor": 8, "rockman/Rockman": 2}  # how often the sprite is looked up; the others: once

def base(s):
    s.before("func _ready", "var port_flash: float = INF")
    s.replace("_physics_process(delta)", "_physics_process(delta: float)")
    s.replace("multiplayer.is_server()", "PortHost.is_host", count=6)
    s.replace("#4:89edf34a438d3b22", "linear_velocity.lerp(", "_physics_process")
    s.replace("clamp(", "clampf(", "stunLevel")
    # The flash follows the stun: send it when that changed. Wherever the game clears it, it has to be sent again afterwards.
    s.before("#10:4efc92460b4b2f10", "port_flash = INF", "_physics_process", 2); s.before("#10:67a6d233b7395022", "port_flash = INF", "_physics_process")
    rate = "#9:46a2475826f2d417"; strength = "#10:8f7106a8f9e4a824"  # the two lines that send it
    s.before(rate, "var port_new: bool = port_flash != currentStunLevel\nif port_new: port_flash = currentStunLevel", "_physics_process")
    for line in (rate, strength): s.before(line, "if port_new:", "_physics_process")

def kind(name):
    def edit(s):
        s.replace("subProcess(delta)", "subProcess(delta: float)")
        s.replace("$Sprite2D", "sprite", "subProcess", SPRITE.get(name, 1))
        if name in SPEED:
            key = '"%s.speed"' % name.split("/")[0]; s.replace("Data.of(%s)" % key, "Data.values[%s]" % key, "subProcess")
        if name in WALKERS:
            s.before("var cp", "var port_at: Vector2 = $HitPosition.global_position", "subProcess")
            s.replace("#7:65396d5845507fb3", "get_closest_point(port_at)", "subProcess")
            s.replace("#10:b773e24ccfc8ea75", "cp.x - port_at.x", "subProcess")
    return edit

def make(read):
    """All changed scripts. read: gives the bytes of one file of the player's pack."""
    todo = {BASE + "Monster.gdc": base, "res://systems/deprecatedtween/DeprecatedTween.gdc":
            lambda s: s.before("#3:76f352c7861ec776", "if inplayback_speed == playback_speed: return", "set_playback_speed")}
    for name in sorted(set(SPEED) | set(WALKERS) | set(SPRITE)): todo[BASE + name + ".gdc"] = kind(name)
    out = {}
    for path, edit in todo.items():
        s = Script(read(path))
        try: edit(s)
        except AssertionError as e: raise AssertionError("%s: %s" % (path, e))
        out[path] = s.data()
    return out
