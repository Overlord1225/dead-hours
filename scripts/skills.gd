extends RefCounted
## Five skills, levels 0 to 5. XP is stored as a running total; the level comes from the table below.
## Effects are applied in player.gd.

signal leveled(skill: String, new_level: int)

const NAMES := ["combat", "fitness", "stealth", "crafting", "survival"]
const LABELS := {"combat": "Combat", "fitness": "Fitness", "stealth": "Stealth", "crafting": "Crafting", "survival": "Survival"}
const HINTS := {
	"combat": "Hit and kill with weapons: more damage, more knockdowns, better aim, quieter weapons",
	"fitness": "Run, fight and carry: faster, slower tiring, more carry weight",
	"stealth": "Move quietly near zombies: they notice you from less far away",
	"crafting": "Craft, build and repair: more recipes, tougher walls and barricades",
	"survival": "Cook, farm and heal: food feeds more, wounds heal faster, bigger harvests",
}
const LEVEL_NAMES := ["Untrained", "Novice", "Competent", "Skilled", "Expert", "Master"]
const MAX_LEVEL := 5
## Total XP needed to reach each level (index = level).
const XP_TOTAL := [0, 375, 1250, 3250, 7250, 14250]
const XP_TOTAL_V2 := [0, 250, 750, 1750, 3500, 6250]  # the table of "v": 2 saves
const XP_SCALE := 2.5  # "v": 1 saves count XP this much cheaper than "v": 2

## Old save skill names -> new skill, for saves made before Phase 3.
const LEGACY := {"fitness": "fitness", "strength": "fitness", "melee": "combat", "shooting": "combat",
	"carpentry": "crafting", "cooking": "survival", "farming": "survival", "medicine": "survival"}

var xp := {}  # skill -> total xp
var xp_mult := 1.0  # the profession's XP modifier, set by the player


func _init() -> void:
	reset()


func reset() -> void:
	for n in NAMES:
		xp[n] = 0.0


static func level_for(total: float) -> int:
	var lv := 0
	for i in range(1, XP_TOTAL.size()):
		if total >= XP_TOTAL[i]:
			lv = i
	return lv


## XP from the "v": 2 table as XP of today: the same level, and as far towards the next.
static func _from_v2(total: float) -> float:
	for l in MAX_LEVEL:
		if total < XP_TOTAL_V2[l + 1]:
			return lerpf(XP_TOTAL[l], XP_TOTAL[l + 1], (total - XP_TOTAL_V2[l]) / (XP_TOTAL_V2[l + 1] - XP_TOTAL_V2[l]))
	return XP_TOTAL[MAX_LEVEL]


func lvl(skill: String) -> int:
	return level_for(float(xp.get(skill, 0.0)))


## Sets a skill to at least this level (profession bonus). Never lowers it.
func grant_level(skill: String, level: int) -> void:
	if xp.has(skill):
		xp[skill] = maxf(float(xp[skill]), float(XP_TOTAL[clampi(level, 0, MAX_LEVEL)]))


func add_xp(skill: String, amount: float) -> void:
	if not xp.has(skill) or lvl(skill) >= MAX_LEVEL or amount <= 0.0:
		return
	var before := lvl(skill)
	xp[skill] = minf(float(XP_TOTAL[MAX_LEVEL]), float(xp[skill]) + amount * xp_mult)
	if lvl(skill) > before:
		leveled.emit(skill, lvl(skill))


## {cur, need, total}: progress inside the current level. At max level need is 0.
func progress(skill: String) -> Dictionary:
	var l := lvl(skill)
	var total := float(xp.get(skill, 0.0))
	if l >= MAX_LEVEL:
		return {"cur": 0.0, "need": 0.0, "total": total}
	return {"cur": total - XP_TOTAL[l], "need": float(XP_TOTAL[l + 1] - XP_TOTAL[l]), "total": total}


func to_save() -> Dictionary:
	return {"xp": xp.duplicate(), "v": 3}


func load_save(d: Dictionary) -> void:
	reset()
	if d.has("xp") and not d.has("level"):
		var v := int(d.get("v", 1))
		for n in NAMES:
			var total := maxf(0.0, float(d["xp"].get(n, 0.0))) * (XP_SCALE if v < 2 else 1.0)
			if v < 3:
				total = _from_v2(total)  # an older save keeps its levels
			xp[n] = clampf(total, 0.0, float(XP_TOTAL[MAX_LEVEL]))
		return
	# Old format: {level: {old skill: 0..10}, xp: {...}}. Keep the best old level, scaled to 0..5.
	var lv: Dictionary = d.get("level", {})
	for old in lv:
		var target: String = LEGACY.get(old, "")
		if target.is_empty():
			continue
		grant_level(target, mini(MAX_LEVEL, int(ceil(int(lv[old]) / 2.0))))
