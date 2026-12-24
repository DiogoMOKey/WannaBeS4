class_name DB
## Tunable data for weapons, melee attacks and skills.
## Numbers come from docs/RESEARCH.md. Lengths are written in reference units and converted with U.
## (est) marks a value with no known figure, chosen by feel.

const U := 0.00593            # metres per reference unit: a 247.8-unit head bone sits at 1.47 m here
const POWER := 2.0            # damage = weapon power x attack factor x this

const HP := 100.0
const SP := 100.0
const SP_REGEN := 14.0        # (est)
const COST_WALLJUMP := 20.0
const COST_DODGE := 20.0
const COST_STUN_BREAK := 90.0
const COST_SPRINT := 10.0     # per second
const WALL_SLAM := 16.0
const HEAD := 2.5             # (est) headshot multiplier
const BACK := 1.5             # (est) shot-from-behind multiplier

## Body hit volumes for gunfire: capsules between two rig joints. [from, to, stop at this fraction, radius, is head]
const HURT := [
	["head", "", 0.0, 0.127, true],
	["hips", "neck", 1.0, 0.140, false],
	["armR", "foreR", 1.0, 0.075, false], ["foreR", "handR", 0.9, 0.070, false],
	["armL", "foreL", 1.0, 0.075, false], ["foreL", "handL", 0.9, 0.070, false],
	["legR", "shinR", 1.0, 0.098, false], ["shinR", "footR", 0.95, 0.090, false],
	["legL", "shinL", 1.0, 0.098, false], ["shinL", "footL", 0.95, 0.090, false],
]
const BODY_R := 0.20          # upright cylinder used by melee shapes
const BODY_H := 1.70

## kind: melee | gun | rail | cannon | sentry. move / amove: speed factor normally / while attacking.
## pattern: sideways and upward offset of each bullet per metre travelled. obj: damage to glass.
const WEAPONS := {
	"plasma": {name = "Arc Saber", kind = "melee", col = Color(0.15, 0.95, 1.0), power = 17.0, move = 1.1, amove = 1.0, range_hint = 2.6,
		combo = ["ps1", "ps2", "ps3"], strong = "ps_strong", alt = "ps_dash", air = "ps_air",
		tip = "LMB combo · hold LMB launch · RMB triple dash-stab · air LMB stun slam. Centre hits deal double"},
	"counter": {name = "Riposte Blade", kind = "melee", col = Color(1.0, 0.45, 0.15), power = 15.0, move = 1.1, amove = 1.0, range_hint = 2.8,
		combo = ["cs1", "cs2", "cs3", "cs4"], strong = "cs_strong", alt = "guard", air = "cs_air",
		tip = "LMB 4-part combo · hold LMB riposte · hold RMB guard, answers melee automatically · air LMB diving slash"},
	"bat": {name = "Surge Bat", kind = "melee", col = Color(0.75, 0.35, 1.0), power = 17.0, move = 1.1, amove = 1.0, range_hint = 2.4,
		combo = ["sb1"], strong = "", alt = "sp1", air = "sb_air",
		tip = "LMB home-run swing · RMB spin, press again up to 5 times for bigger hits · air LMB slam"},
	"smg": {name = "Quad SMG", kind = "gun", col = Color(0.3, 1.0, 0.55), power = 7.0, move = 1.0, amove = 1.0, range_hint = 11.0,
		mag = 30, reserve = 90, burst = 4, step = 0.125, reload = 2.0, auto = true, sfx = "smg", kick = 0.5, obj = 5.0,
		pattern = [Vector2(0, 0), Vector2(.02, -.02), Vector2(-.02, -.02), Vector2(0, .04)], tip = "4-round burst that opens into a triangle"},
	"revolver": {name = "Scatter Revolver", kind = "gun", col = Color(1.0, 0.8, 0.2), power = 7.5, move = 1.0, amove = 0.9, range_hint = 7.0,
		mag = 7, reserve = 14, burst = 1, pellets = true, step = 0.833, reload = 3.0, auto = false, sfx = "revolver", kick = 1.8, obj = 5.0,
		falloff = 3000 * U, push = [0.1, 1700 * U, 5000 * U],
		pattern = [Vector2(0, .02), Vector2(0, -.04), Vector2(.04, .04), Vector2(-.04, .04)], tip = "4 pellets that push targets back. Weaker at range"},
	"semi": {name = "Burst Rifle", kind = "gun", col = Color(0.4, 0.7, 1.0), power = 5.3, move = 1.0, amove = 0.9, range_hint = 22.0, zoom = 25.0,
		mag = 30, reserve = 90, burst = 4, step = 0.125, reload = 2.0, auto = false, sfx = "semi", kick = 0.5, obj = 5.0,
		pattern = [Vector2(0, .01), Vector2(.005, -.005), Vector2(-.005, -.005), Vector2(0, 0)], tip = "Tight 4-round burst per click · RMB zoom"},
	"hmg": {name = "Rotary Gun", kind = "gun", col = Color(1.0, 0.3, 0.3), power = 11.0, move = 0.85, amove = 0.5, range_hint = 14.0, heavy = true, spin = 0.75,
		mag = 100, reserve = 100, burst = 1, step = 0.1429, reload = 5.0, auto = true, sfx = "hmg", kick = 0.35, obj = 10.0,
		jitter = 0.06, pattern = [Vector2(0, 0)], tip = "Spins up, then shreds. Slow while firing, and cannot dodge or sprint"},
	"rail": {name = "Coil Rifle", kind = "rail", col = Color(0.35, 0.5, 1.0), power = 15.0, full = 4.0, charge = 3.0, move = 1.0, amove = 0.8, range_hint = 30.0, zoom = 15.0,
		head = 2.0, pierce = 0.7, mag = 4, reserve = 12, shell = 1.0, step = 1.25, sfx = "rail", kick = 3.0, obj = 20.0, obj_full = 50.0,
		tip = "Hold to charge, release to fire. A full charge launches, slows and pierces · RMB scope"},
	"cannon": {name = "Shell Launcher", kind = "cannon", col = Color(1.0, 0.35, 0.65), power = 18.0, full = 2.5, charge = 2.0, move = 1.0, amove = 0.7, range_hint = 15.0, zoom = 15.0,
		radius = 280 * U, radius_full = 480 * U, edge = 0.22, mag = 5, reserve = 15, shell = 1.0, step = 1.667, sfx = "cannon", kick = 2.5, obj = 50.0, obj_full = 100.0,
		tip = "Instant blast where you aim. Hold to charge for damage and size. It hurts you too"},
	"sentry": {name = "Auto Turret", kind = "sentry", col = Color(0.6, 1.0, 0.3), power = 5.5, move = 1.0, amove = 1.0, range_hint = 12.0,
		mag = 3, shell = 9.0, step = 2.0, sfx = "reload", kick = 0.0, obj = 10.0,
		hp = 110.0, reach = 4000 * U, arc = 120.0, arc_v = 40.0, build = 2.5, every = 0.3, life = 25.0,
		tip = "Deploy a turret facing where you look. Takes 2.5 s to start; blind behind"},
}
const WEAPON_ORDER := ["plasma", "counter", "bat", "smg", "revolver", "semi", "hmg", "rail", "cannon", "sentry"]

## Melee. Every hit has a wide shape for `dmg` and a thin centre line for `crit`; landing both adds them up.
##   shape: [kind, forward start, height of centre, ...] box: width, height, length | fan: radius, height, degrees | cyl: radius, height
##   line:  [forward start, height, length]        blow: [away, up] launch        push: [seconds, speed, deceleration]
##   hold:  seconds the victim cannot move         flinch: seconds of slowed movement
## dur: attack length. lag: extra wait before the next melee attack unless chained. chain: earliest follow-up.
const SHOVE := [0.1, 2000 * U, 5000 * U]
const ATTACKS := {
	"ps1": {dur = .35, move = .8, anim = "slash_r", hits = [{at = .2, dmg = .5, crit = .5, shape = ["fan", 50, 140, 425, 350, 120], line = [50, 250, 300], flinch = .3, obj = 10}]},
	"ps2": {dur = .35, move = .8, anim = "slash_l", hits = [{at = .2, dmg = .5, crit = .5, shape = ["fan", 50, 140, 425, 350, 120], line = [50, 250, 300], flinch = .3, obj = 10}]},
	"ps3": {dur = .35, move = .8, anim = "slash_r", hits = [{at = .2, dmg = .5, crit = .5, shape = ["fan", 50, 140, 425, 350, 120], line = [50, 250, 300], flinch = .3, obj = 10}]},
	"ps_strong": {dur = .65, move = .8, anim = "heavy", hits = [{at = .4, dmg = 1.0, crit = 1.0, shape = ["box", 0, 250, 200, 200, 500], line = [0, 250, 400], blow = [3000, 2000], obj = 20}]},
	"ps_dash": {dur = .75, lag = 1.25, anim = "stab", dash = 16.0, dash_time = .5, hits = [
		{at = .2, dmg = .4, shape = ["box", -100, 200, 300, 250, 350], hold = 1.0, obj = 20},
		{at = .4, dmg = .4, crit = 1.0, shape = ["box", -100, 200, 300, 250, 350], line = [-100, 200, 400], hold = 1.0, obj = 20},
		{at = .5, dmg = .4, shape = ["box", -100, 200, 300, 250, 350], hold = 1.0, obj = 20}]},
	"ps_air": {dur = 9.0, anim = "plunge", plunge = 7500, float_t = .4, recover = .5, lag = .5, unblockable = true, hits = [
		{at = 0, dmg = .5, crit = .5, shape = ["box", 50, 0, 300, 750, 750], line = [50, 50, 400], stun = [3.5, 1.0], obj = 50}]},
	"cs1": {dur = .8, lag = .25, move = 1.0, anim = "slash_r", hits = [
		{at = .1, dmg = .5, shape = ["box", 100, 250, 300, 350, 350], push = SHOVE, flinch = .2, obj = 10},
		{at = .35, dmg = .5, crit = 1.0, shape = ["box", 100, 250, 300, 350, 350], line = [100, 250, 400], push = SHOVE, flinch = .2, obj = 10}]},
	"cs2": {dur = .6, lag = .4, move = 1.0, anim = "slash_l", hits = [
		{at = .1, dmg = 1.0, shape = ["box", 100, 250, 300, 350, 350], push = SHOVE, flinch = .2, obj = 20},
		{at = .25, dmg = 0.0, crit = 1.0, line = [100, 250, 400]}]},
	"cs3": {dur = .8, lag = .3, move = 1.0, anim = "slash_r", hits = [{at = .3, dmg = 1.0, crit = 1.0, shape = ["box", 100, 250, 300, 350, 500], line = [100, 250, 400], push = SHOVE, flinch = .2, obj = 20}]},
	"cs4": {dur = 1.15, lag = .3, move = 1.0, anim = "spin", hits = [
		{at = .05, dmg = .75, shape = ["box", 100, 250, 300, 350, 500], flinch = .2, obj = 20},
		{at = .65, dmg = .75, crit = 1.5, shape = ["box", 100, 250, 300, 350, 500], line = [100, 250, 400], blow = [3000, 2000], obj = 20}]},
	"cs_strong": {dur = 1.0, lag = .5, move = .6, anim = "upper", unblockable = true, hits = [{at = .35, dmg = 1.5, crit = 1.5, shape = ["box", 100, 250, 300, 600, 600], line = [100, 250, 400], blow = [3000, 3000], obj = 30}]},
	"cs_air": {dur = .85, lag = 1.5, anim = "spin", float_t = .4, dive = [6000, 4000, .6], hits = [{at = .6, dmg = 1.5, crit = 1.5, shape = ["cyl", 0, 0, 500, 300], line = [0, 250, 400], push = SHOVE, hold = .5, obj = 50}]},
	"sb1": {dur = .65, move = .8, anim = "bat", hits = [{at = .4, dmg = 1.0, crit = 1.0, shape = ["box", -100, 200, 500, 240, 550], line = [-100, 200, 450], blow = [4000, 2600], obj = 20}]},
	"sp1": {dur = .7, lag = .3, move = 1.5, anim = "spin", next = "sp2", hits = [{at = .15, dmg = .2, shape = ["cyl", 0, 250, 400, 100], obj = 10}, {at = .3, dmg = .2, shape = ["cyl", 0, 250, 400, 100], obj = 10}]},
	"sp2": {dur = .7, lag = 1.0, move = 1.5, anim = "spin", next = "sp3", hits = [{at = .15, dmg = .35, shape = ["cyl", 0, 250, 400, 100], obj = 10}, {at = .3, dmg = .35, shape = ["cyl", 0, 250, 400, 100], obj = 10}]},
	"sp3": {dur = .7, lag = 1.3, move = 1.5, anim = "spin", next = "sp4", hits = [{at = .15, dmg = .5, shape = ["cyl", 0, 250, 400, 100], obj = 10}, {at = .3, dmg = .5, shape = ["cyl", 0, 250, 400, 100], blow = [2000, 1400], obj = 10}]},
	"sp4": {dur = .7, lag = 1.2, move = 1.5, anim = "spin", next = "sp5", hits = [{at = .15, dmg = .7, gold = true, shape = ["cyl", 0, 250, 400, 100], obj = 10}, {at = .3, dmg = .7, gold = true, shape = ["cyl", 0, 250, 400, 100], obj = 10}]},
	"sp5": {dur = .7, lag = 1.6, move = 1.5, anim = "spin", hits = [{at = .15, dmg = 1.0, gold = true, shape = ["cyl", 0, 250, 400, 100], obj = 10}, {at = .3, dmg = 1.0, gold = true, shape = ["cyl", 0, 250, 400, 100], blow = [2000, 1400], obj = 10}]},
	"sb_air": {dur = 9.0, anim = "plunge", plunge = 7500, float_t = .2, recover = .5, lag = .6, unblockable = true, hits = [
		{at = 0, dmg = 1.9, crit = 1.5, shape = ["box", 50, 150, 200, 600, 500], line = [50, 50, 400], hold = 1.0, obj = 50}]},
}

const SKILLS := {
	"fly": {name = "Jet Wings", col = Color(0.5, 0.95, 1.0), start = 20.0, drain = 5.2, speed = 0.8, rise = 1500 * U, climb = 700 * U,
		tip = "Hold: wings. 20 SP + 5.2 SP/s. Quick lift-off, then Space climbs and Ctrl drops. Slow sideways"},
	"anchor": {name = "Sky Board", col = Color(1.0, 0.8, 0.25), start = 35.0, reach = 3500 * U, speed = 6000 * U, wait = 0.2,
		tip = "35 SP. Hold to ready the board (jump off it), release to launch at your crosshair, up to 21 m"},
	"shield": {name = "Barrier", col = Color(0.35, 0.65, 1.0), start = 1.0, drain = 10.0, delay = 1.25, per_dmg = 0.25,
		tip = "Hold: front barrier stops ranged fire. 10 SP/s after 1.25 s, plus SP per hit. A melee attack drops it"},
	"block": {name = "Wall Drop", col = Color(0.55, 1.0, 0.6), start = 33.0, hp = 150.0, life = 60.0,
		tip = "33 SP: raise a wall (also under you in the air). 150 HP, one at a time, 60 s"},
	"invis": {name = "Ghost", col = Color(0.8, 0.8, 1.0), start = 20.0, drain = 4.0, fade = 1.0,
		tip = "Hold: 20 SP + 4 SP/s. Unseen standing still, faint when moving. Attacking ends it"},
	"metal": {name = "Steel Skin", col = Color(0.85, 0.88, 0.95), start = 20.0, drain = 8.0, delay = 2.0, heal = 3.0, armour = 0.8, reflect = 0.15,
		tip = "Hold: steel statue. Takes 80% less damage, returns 15% and heals 3 HP/s. You cannot move"},
	"bind": {name = "Snare", col = Color(1.0, 0.4, 0.8), start = 30.0, time = 3.0, reach = 3000 * U,
		tip = "30 SP: root the enemy in your crosshair for 3 s, up to 18 m. They can still fight"},
}
const SKILL_ORDER := ["fly", "anchor", "shield", "block", "invis", "metal", "bind"]

## Cast. paint: material slot -> [colour, repaint 0..1, gain]. Base models are CC0 (docs/ASSETS.md).
const CAST := [
	{name = "YOU", model = "azur", accent = Color(.12, .48, 1.0), armor = Color(.82, .84, .88), gear = "headset", bulk = .035, cuff = 1.12, leg = 1.30,
		paint = {Hair = [Color(.16, .20, .34), .8, 5.0], Shoes = [Color(.9, .92, .95), .8, 2.0], Gloves = [Color(.09, .10, .12), 1.0, 1.0]}},
	{name = "Rin-9", model = "rin", accent = Color(1.0, .30, .55), armor = Color(.86, .86, .90), gear = "none", belt = 1.0, belt_y = .10,
		paint = {Hair = [Color(1.0, .58, .70), 1.0, 40.0], Top = [Color(.20, .21, .27), 1.0, 1.0], Leggings = [Color(.10, .10, .13), 1.0, 1.0], Boots = [Color(.12, .12, .15), 1.0, 1.0], Gloves = [Color(.10, .10, .13), 1.0, 1.0]}},
	{name = "Volk", model = "volk", hair_base = Color(.94, .47, .34), accent = Color(1.0, .46, .08), armor = Color(.30, .32, .36), gear = "headset", bulk = .02, leg = 1.30,
		paint = {Gloves = [Color(.08, .08, .10), 1.0, 1.0]}},
	{name = "Mochi", model = "mochi", accent = Color(.92, .12, .20), armor = Color(.20, .20, .25), gear = "none", belt = 1.0, belt_y = .10,
		paint = {Leggings = [Color(.09, .08, .12), 1.0, 1.0], Boots = [Color(.10, .09, .13), 1.0, 1.0], Gloves = [Color(.09, .08, .12), 1.0, 1.0]}},
	{name = "Kestrel", model = "kestrel", accent = Color(.10, .85, .72), armor = Color(.84, .88, .92), gear = "none", belt = .96, belt_y = .10,
		paint = {Leggings = [Color(.10, .13, .30), 1.0, 1.0], Gloves = [Color(.10, .13, .28), 1.0, 1.0]}},
]
