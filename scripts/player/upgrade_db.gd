class_name UpgradeDB
## The dragon's life story: the forms it grows through, and every evolution it can choose.
##
## Forms come with level (one level per wave). Evolutions are picked between waves.
## Each evolution has ranks: [what it does, how the body changes]. The numbers behind the words are
## applied in Dragon.recalculate(), and the body changes are drawn in DragonModel.

## The six forms, the level each begins at, and the line shown when you reach it.
const FORMS: Array[Dictionary] = [
	{"name": "Hatchling", "level": 1, "line": "Small, loud and very sure of itself."},
	{"name": "Wyrmling", "level": 10, "line": "Your scales harden. Something hungrier wakes."},
	{"name": "Juvenile Drake", "level": 20, "line": "Your wings can carry a storm now."},
	{"name": "Young Dragon", "level": 30, "line": "Soldiers have started telling stories about you."},
	{"name": "Full Dragon", "level": 40, "line": "They send armies. You hardly look up."},
	{"name": "Elder Dragon", "level": 50, "line": "Kings are buried with less gold than you sleep on."},
]

const BITE_LEVEL := 10 ## level that unlocks the bite
const GUST_LEVEL := 20 ## level that unlocks the wing blast
const WALL_LEVEL := 40 ## level that unlocks the flame wall

## Every upgrade. Each rank is one card: [what it does, what changes on the body].
const TRACKS := {
	# --- body ---
	&"heart": {"name": "Dragonheart", "color": Color("ff5a6e"), "ranks": [
		["+30 max health, and heal 30 now", "A heartstone kindles in the chest"],
		["+30 max health, and heal 30 now", "Golden belly plates"],
		["+30 max health, and heal 30 now", "The heartstone swells"],
		["+30 max health, and heal 30 now", "Gold spreads up the flanks"],
		["+30 max health, and heal 30 now", "A blazing great heart"]]},
	&"growth": {"name": "Old Blood", "color": Color("e8743b"), "ranks": [
		["+10% size and reach, +18% claw damage", "Larger, with longer horns"],
		["+10% size and reach, +18% claw damage", "Larger, with a heavier brow"],
		["+10% size and reach, +18% claw damage", "Larger, with a second pair of horns"],
		["+10% size and reach, +18% claw damage", "Larger, with sweeping cheek horns"],
		["+10% size and reach, +18% claw damage", "Colossal, with a nose horn"]]},
	&"scales": {"name": "Iron Scales", "color": Color("9fb4c8"), "ranks": [
		["Take 12% less damage", "Iron plates along the spine"],
		["Take 12% less damage", "Iron pauldrons"],
		["Take 12% less damage", "An iron war-crest"],
		["Take 12% less damage", "Iron greaves and tail plates"]]},
	&"regen": {"name": "Slow Ember", "color": Color("ff8fb0"), "ranks": [
		["Regrow 1 health every second", "Ember crystals between the shoulders"],
		["Regrow 2 health every second", "A longer row of crystals"],
		["Regrow 3 health every second", "A ridge of living crystal"]]},
	&"swift": {"name": "Quick Blood", "color": Color("8fe07a"), "ranks": [
		["+8% movement speed", "Spurs on the hind legs"],
		["+8% movement speed", "Fins on the hind legs"],
		["+8% movement speed", "Fins lit like coals"]]},
	&"thorns": {"name": "Cinder Hide", "color": Color("d9743a"), "ranks": [
		["Anyone who hits you up close takes 15 and burns", "Quills along the flanks"],
		["Cinder Hide deals 30 instead of 15", "Longer quills"],
		["Cinder Hide deals 50 instead of 30", "Quills tipped with embers"]]},
	# --- claws and tail ---
	&"talons": {"name": "Razor Talons", "color": Color("f4e3c1"), "ranks": [
		["+22% claw damage, +8% claw speed", "Longer talons"],
		["+22% claw damage, +8% claw speed", "Heavier forearms"],
		["+22% claw damage, +8% claw speed", "Obsidian talons"],
		["+22% claw damage, +8% claw speed", "Hooked obsidian talons"],
		["+22% claw damage, +8% claw speed", "Talons with a burning edge"]]},
	&"knuckle": {"name": "Crushing Blows", "color": Color("c9a98a"), "ranks": [
		["All your attacks knock back 40% harder", "Bone knuckles on the forelegs"],
		["Enemies thrown into stone take 25 damage", "Heavier knuckles"],
		["+40% knockback, and stone deals 50", "Spurs at the elbows"],
		["+40% knockback, and stone deals 90", "Great crushing fists"]]},
	&"tail": {"name": "Scourge Tail", "color": Color("b58cff"), "ranks": [
		["Each claw attack also whips your tail behind you", "A spiked tail"],
		["Tail whip hits 50% harder and reaches farther", "A bone mace on the tail"],
		["Tail whip hits 50% harder and sets enemies alight", "A burning tail blade"]]},
	&"stagger": {"name": "Rattling Blows", "color": Color("bfe6ff"), "ranks": [
		["Claws, tail, bite and ramming have a 15% chance to stagger", "A pale band glows on each foreleg"],
		["30% chance to stagger. Staggered enemies drop their attack", "A second glowing band"],
		["45% chance to stagger", "A third glowing band"],
		["60% chance to stagger", "Forelegs ringed with light"]]},
	&"crit": {"name": "Cruel Eye", "color": Color("ff4d4d"), "ranks": [
		["10% chance for claws, tail, bite and ramming to hit twice as hard", "A second pair of eyes"],
		["20% chance to hit twice as hard", "A third pair of eyes"],
		["30% chance to hit twice as hard", "A burning eye opens on the brow"]]},
	&"maw": {"name": "Hungry Maw", "color": Color("d13b4f"), "ranks": [
		["Heal 2 health per kill", "Longer fangs"],
		["Heal 4 health per kill", "Red war-stripes"],
		["Heal 6 health per kill", "Burning eyes and great fangs"]]},
	# --- fire ---
	&"furnace": {"name": "Deep Furnace", "color": Color("ff9a3c"), "ranks": [
		["+35 fire capacity", "Embers show between the scales"],
		["+35 fire capacity", "Molten cracks along the flanks"],
		["+35 fire capacity", "The throat glows"],
		["+35 fire capacity", "Magma veins, nose to tail"]]},
	&"flame": {"name": "White Flame", "color": Color("ffe27a"), "ranks": [
		["+30% damage from fire breath, burning and flame walls", "Ear fins and brighter fire"],
		["+30% damage from fire breath, burning and flame walls", "Broad fins and golden fire"],
		["+30% damage from fire breath, burning and flame walls", "Blue fire"],
		["+30% damage from fire breath, burning and flame walls", "A crown of violet fire"]]},
	&"bellows": {"name": "Bellows Lungs", "color": Color("ff7043"), "ranks": [
		["Fire refills 45% faster, +4 fire per kill", "Vents open along the back"],
		["Fire refills 45% faster, +4 fire per kill", "Taller vents"],
		["Fire refills 45% faster, +4 fire per kill", "A second row of vents"],
		["Fire refills 45% faster, +4 fire per kill", "Vents that never stop burning"]]},
	&"wildfire": {"name": "Wildfire", "color": Color("ff6a2e"), "ranks": [
		["Fire breath is 30% wider and 12% longer", "A broader jaw"],
		["Fire breath is 30% wider and 12% longer", "Flame sacs at the throat"],
		["Fire breath is 30% wider and 12% longer", "Glowing jaw fins"]]},
	&"pyre": {"name": "Pyre Heart", "color": Color("ffb52e"), "ranks": [
		["Burning enemies burst when they die, for 20 nearby", "Smouldering spots on the tail"],
		["Bursts deal 40 and reach farther", "The spots spread up the flanks"],
		["Bursts deal 70 and reach farther", "The whole hide smoulders"]]},
	# --- movement ---
	&"wings": {"name": "Storm Wings", "color": Color("7fd6e8"), "ranks": [
		["Lunge 16% farther, ready 18% sooner", "Wider wings"],
		["Lunge 16% farther, ready 18% sooner", "Broad, ribbed wings"],
		["Lunge 16% farther, ready 18% sooner", "Great storm-tipped wings"],
		["Lunge 16% farther, ready 18% sooner", "A second pair of wings"]]},
	&"ram": {"name": "Battering Lunge", "color": Color("ffb878"), "ranks": [
		["Lunge hits everyone in its path for 30 and knocks them back", "A bony plate on the brow"],
		["Lunge hits for 45 and knocks back 30% harder", "A heavier plate with side spurs"],
		["Lunge hits for 65 and leaves a trail of fire", "Heels that burn"],
		["Lunge hits for 90 and ends in a shockwave", "Curled battering horns"]]},
	# --- bite, from level 10 ---
	&"bite": {"name": "Deep Bite", "color": Color("ff7a8a"), "needs": BITE_LEVEL, "ranks": [
		["Bite: +35% damage and +40% healing", "Tusks in the lower jaw"],
		["Bite: +35% damage and +40% healing", "Longer tusks"],
		["Bite: +35% damage and +40% healing", "Black iron tusks"]]},
	&"hunger": {"name": "Endless Hunger", "color": Color("b8203a"), "needs": BITE_LEVEL, "ranks": [
		["Bite: ready 20% sooner", "A bloodied jaw"],
		["Bite: ready 20% sooner, and reaches farther", "Blood-red throat scales"],
		["Bite: a killing bite is ready again at once", "A gullet that glows red"]]},
	&"dread": {"name": "Dread Maw", "color": Color("b48cff"), "needs": BITE_LEVEL, "ranks": [
		["Bite: a killing bite has a 40% chance to make nearby enemies flee", "A pale skull mark around the eyes"],
		["Bite: 70% chance, wider, and they flee for longer", "The skull mark covers the snout"],
		["Bite: every killing bite makes nearby enemies flee for 2 seconds", "A frill of black thorns"]]},
	# --- wing blast, from level 20 ---
	&"gale": {"name": "Gale Wings", "color": Color("9fe8f5"), "needs": GUST_LEVEL, "ranks": [
		["Wing blast: +20% reach and +30% push", "Long wing fingers"],
		["Wing blast: +20% reach and +30% push", "Longer, hooked wing fingers"],
		["Wing blast: +20% reach and +30% push", "Storm-lit wing fingers"]]},
	&"razor": {"name": "Razor Wind", "color": Color("d6e4ff"), "needs": GUST_LEVEL, "ranks": [
		["Wing blast: +70% damage, and slows for 2 seconds", "Bone blades on the wings"],
		["Wing blast: +70% damage, ready 15% sooner", "Longer wing blades"],
		["Wing blast: +70% damage, ready 15% sooner", "Obsidian wing blades"]]},
	# --- flame wall, from level 40 ---
	&"rampart": {"name": "Flame Rampart", "color": Color("ff8a3c"), "needs": WALL_LEVEL, "ranks": [
		["Flame wall: 25% longer, and burns 1 second more", "A low sail of fire down the back"],
		["Flame wall: 25% longer, and burns 1 second more", "The sail grows taller"],
		["Flame wall: 25% longer, and burns 1 second more", "Fire from the neck to the tail"]]},
	&"hellgate": {"name": "Hellfire", "color": Color("ff5a3c"), "needs": WALL_LEVEL, "ranks": [
		["Flame wall: +40% damage, ready 15% sooner", "Smouldering shoulders"],
		["Flame wall: +40% damage, ready 15% sooner", "Shoulders ablaze"],
		["Flame wall: +40% damage, ready 15% sooner", "A mantle of fire around the neck"]]},
}


## How many ranks an upgrade has.
static func rank_count(id: StringName) -> int:
	return (TRACKS[id]["ranks"] as Array).size()


## 0..5, from the dragon's level.
static func stage_for(level: int) -> int:
	var s := 0
	for i in FORMS.size():
		if level >= int(FORMS[i]["level"]):
			s = i
	return s


## Name of the form a dragon has at this level.
static func form_name(level: int) -> String:
	return FORMS[stage_for(level)]["name"]


## True once the dragon is high enough level for this upgrade.
static func is_unlocked(id: StringName, level: int) -> bool:
	return level >= int(TRACKS[id].get("needs", 1))


## Picks distinct evolutions that still have a rank to give, for a dragon about to reach `level`.
## A finished evolution never comes back. `avoid` is the previous offer, shown less often.
static func offer(ranks: Dictionary, level: int, count := 3, avoid: Array[StringName] = []) -> Array[StringName]:
	var pool: Array[StringName] = []
	for id: StringName in TRACKS:
		# Only upgrades that are unlocked and not finished
		if int(ranks.get(id, 0)) < rank_count(id) and is_unlocked(id, level):
			pool.append(id)
	var out: Array[StringName] = []
	# A freshly unlocked ability always gets one of its own cards in the next offer.
	for id in pool:
		var needs := int(TRACKS[id].get("needs", 1))
		if needs > 1 and level - needs <= 1 and out.is_empty():
			out.append(id)
	# Fill the rest by weighted luck
	while out.size() < count and out.size() < pool.size():
		var total := 0.0
		var weights := {}
		for id in pool:
			if out.has(id):
				continue
			var w := 1.0
			# Shown last time, so less likely now
			if avoid.has(id):
				w *= 0.3
			if int(ranks.get(id, 0)) > 0:
				w *= 1.35 # Lean toward finishing what you started
			if TRACKS[id].has("needs"):
				w *= 1.5
			weights[id] = w
			total += w
		# Pick one: heavier weights take up more of the roll
		var roll := randf() * total
		for id: StringName in weights:
			roll -= weights[id]
			if roll <= 0.0:
				out.append(id)
				break
	out.shuffle()
	return out


## A plausible set of evolutions for a dragon that grew up to `level`. Used by practice mode.
static func random_build(level: int) -> Dictionary:
	var ranks := {}
	# One pick per level, just as in a real run
	for n in range(2, level + 1):
		var picks := offer(ranks, n, 1)
		if picks.is_empty():
			break
		ranks[picks[0]] = int(ranks.get(picks[0], 0)) + 1
	return ranks
