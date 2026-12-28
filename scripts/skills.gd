extends RefCounted
## Skill levels and XP. Skills improve with use. Effects are applied in player.gd.

signal leveled(skill: String, new_level: int)

const NAMES := ["fitness", "strength", "melee", "shooting", "carpentry", "cooking", "farming", "medicine"]
const LABELS := {
	"fitness": "Fitness", "strength": "Strength", "melee": "Melee", "shooting": "Shooting",
	"carpentry": "Carpentry", "cooking": "Cooking", "farming": "Farming", "medicine": "Medicine",
}
const HINTS := {
	"fitness": "Faster movement, slower tiring",
	"strength": "More carry weight, harder melee hits",
	"melee": "Stronger, quicker melee attacks",
	"shooting": "Tighter aim, longer range",
	"carpentry": "Sturdier barricades and walls, better recipes",
	"cooking": "Cooked food feeds more",
	"farming": "Bigger harvests",
	"medicine": "Wounds heal faster, bandages heal more",
}
const MAX_LEVEL := 10

var level := {}
var xp := {}


func _init() -> void:
	reset()


func reset() -> void:
	for n in NAMES:
		level[n] = 0
		xp[n] = 0.0


func lvl(skill: String) -> int:
	return int(level.get(skill, 0))


func xp_needed(skill: String) -> float:
	return 60.0 * (lvl(skill) + 1)


func add_xp(skill: String, amount: float) -> void:
	if not level.has(skill) or lvl(skill) >= MAX_LEVEL:
		return
	xp[skill] = float(xp[skill]) + amount
	while lvl(skill) < MAX_LEVEL and float(xp[skill]) >= xp_needed(skill):
		xp[skill] = float(xp[skill]) - xp_needed(skill)
		level[skill] = lvl(skill) + 1
		leveled.emit(skill, lvl(skill))


func to_save() -> Dictionary:
	return {"level": level.duplicate(), "xp": xp.duplicate()}


func load_save(d: Dictionary) -> void:
	reset()
	var lv: Dictionary = d.get("level", {})
	var x: Dictionary = d.get("xp", {})
	for n in NAMES:
		level[n] = clampi(int(lv.get(n, 0)), 0, MAX_LEVEL)
		xp[n] = float(x.get(n, 0.0))
