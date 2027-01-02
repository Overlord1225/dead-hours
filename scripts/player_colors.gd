extends RefCounted
## The colours players are told apart by, and which one a joiner gets. The host alone picks (world.gd).
## Never red or orange: those rim the zombies in attack reach and near by.

const COLORS: Array[Color] = [
	Color("#4484fa"),  # blue
	Color("#36a845"),  # green
	Color("#f2d23a"),  # yellow
	Color("#a6e22e"),  # lime
	Color("#b066ea"),  # purple
	Color("#25c6d6"),  # cyan
	Color("#f577b8"),  # pink
	Color("#f2f2f2"),  # white
]


## An index into COLORS for the player `uid`: the saved one if nobody has it, else a random free one. `saved` is
## uid -> index of everyone who ever had one (not changed here), `in_use` the indexes of those in the game now.
static func pick(saved: Dictionary, uid: String, in_use: Array, rng: RandomNumberGenerator) -> int:
	var mine := int(saved.get(uid, -1))
	if mine >= 0 and mine < COLORS.size() and not in_use.has(mine):
		return mine
	var held: Array = []  # by somebody else, here or not
	for other in saved:
		if other != uid:
			held.append(int(saved[other]))
	var free: Array = range(COLORS.size()).filter(func(i): return not in_use.has(i) and not held.has(i))
	if free.is_empty():
		free = range(COLORS.size()).filter(func(i): return not in_use.has(i))
	if free.is_empty():  # more players than colours
		var fewest := in_use.size()
		for i in COLORS.size():
			fewest = mini(fewest, in_use.count(i))
		free = range(COLORS.size()).filter(func(i): return in_use.count(i) == fewest)
	return free[rng.randi_range(0, free.size() - 1)]
