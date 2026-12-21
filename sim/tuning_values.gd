class_name TuningValues
extends RefCounted
## Every size, balance and feel number (design §5). The built-in values below
## are the defaults; from_file() overrides any that tuning.cfg sets. Property
## names match the keys in tuning.cfg, grouped by the sections in KEYS.

const KEYS := {
	farm = ["art_width", "art_height", "scale", "soil_width", "soil_height", "max_mound"],
	ants = ["worker_width", "worker_height", "queen_width", "queen_height",
		"drone_width", "drone_height", "worker_speed", "queen_speed",
		"rest_min_seconds", "rest_max_seconds", "queen_rest_min_seconds",
		"queen_rest_max_seconds", "queen_shuffle_cells"],
	tunnels = ["tunnel_width", "chamber_width", "chamber_height", "tunnel_gap",
		"join_chance", "wall_cost", "max_connector_points"],
	colony = ["start_workers", "start_piles"],
	digging = ["open_base", "open_per_ant", "open_max_share", "digger_share", "min_diggers",
		"chamber_diggers", "lead_diggers", "dig_seconds", "pellet_seconds", "drop_min_cells", "drop_max_cells"],
	refilling = ["fill_seconds", "refill_minutes", "refill_jitter", "refill_at_share",
		"use_half_life_minutes"],
	food = ["pile_crumbs", "max_piles", "pile_scraps", "chamber_crumbs",
		"max_food_chambers", "next_food_chamber_at", "meal_hours", "queen_meal_minutes",
		"eat_seconds", "crumb_seconds", "feed_below", "waste_columns"],
	young = ["clutch_min", "clutch_max", "clutch_minutes", "egg_minutes", "larva_minutes",
		"max_colony", "drone_chance", "drone_from_workers", "max_drones",
		"second_brood_at", "max_brood_chambers"],
	jobs = ["food_share", "waste_carriers", "skip_chance", "nurse_share"],
	aging = ["worker_hours", "drone_hours", "life_jitter", "start_age_max", "keep_workers",
		"clean_at"],
	trouble = ["dirty_at", "hungry_hours", "trouble_speed", "trouble_aging"],
	drones = ["fly_chance", "fly_speed", "fly_loops_min", "fly_loops_max", "sky_low", "sky_high",
		"loop_min_width", "loop_max_width", "loop_min_height", "loop_max_height", "sky_margin"],
	behaviors = ["greet_chance", "greet_seconds", "greet_repeat_seconds", "greet_ant_seconds",
		"greet_distance", "clean_chance", "clean_min_seconds", "clean_max_seconds"],
	view = ["turn_seconds", "turn_smooth_seconds"],
}

# [farm]
var art_width := 256
var art_height := 176
var scale := 4
var soil_width := 232
var soil_height := 96
var max_mound := 15
# [ants] sizes in art px; speeds in cells per second of farm time
var worker_width := 6
var worker_height := 3
var queen_width := 11
var queen_height := 5
var drone_width := 7
var drone_height := 3
var worker_speed := 5.0
var queen_speed := 2.5
var rest_min_seconds := 5.0
var rest_max_seconds := 30.0
## The queen rests longer, then shuffles 1 to queen_shuffle_cells cells (within
## her chamber once she's in it).
var queen_rest_min_seconds := 60.0
var queen_rest_max_seconds := 180.0
var queen_shuffle_cells := 3
# [tunnels] in soil cells
var tunnel_width := 4
var chamber_width := 20
var chamber_height := 9
var tunnel_gap := 6
var join_chance := 0.25
var wall_cost := 2.5
## Longest tunnel to a food or brood chamber, in points (2 cells apart).
var max_connector_points := 25
# [colony]
var start_workers := 5
var start_piles := 1  # food piles on the surface of a new farm
# [digging] open space aims for open_base + open_per_ant per adult, capped
var open_base := 600
var open_per_ant := 80
var open_max_share := 0.25
## At most this share of the workers dig or refill at once (never under 1).
var digger_share := 1.0 / 3.0
var min_diggers := 3  # always allowed, so a new farm's few workers don't idle
var chamber_diggers := 3  # diggers one chamber may have at once (a tunnel has 1)
var lead_diggers := 2  # diggers a tunnel leading to a chamber may have at once
var dig_seconds := 2.0  # to bite out one pellet's worth
var pellet_seconds := 1.0  # to drop or pick up a pellet
## Pellets land this many cells beyond either side of the entrance.
var drop_min_cells := 3
var drop_max_cells := 12
# [refilling] (design §5.1 "Never finished")
var fill_seconds := 2.0  # to pack one bite of soil back in
## A refill is due this long (farm minutes, +-jitter) after the last one ends,
## or after open space first reaches refill_at_share of the target.
var refill_minutes := 30.0
var refill_jitter := 0.2
## Refilling only starts while open space is at least this share of the target.
var refill_at_share := 0.9
## How fast tunnel use fades: it halves every this many farm minutes.
var use_half_life_minutes := 120.0

# [food] (design §5.5)
var pile_crumbs := 40  # crumbs in one Feed pile
var max_piles := 3  # piles on the surface at once; Feed does nothing past this
var pile_scraps := 3  # scraps a finished pile leaves
var chamber_crumbs := 40  # crumbs one food chamber holds
var max_food_chambers := 3
## The next food chamber is planned once every dug one is this full.
var next_food_chamber_at := 0.75
var meal_hours := 8.0  # workers and drones eat this often
var queen_meal_minutes := 60.0  # the queen is fed this often
var eat_seconds := 2.0
var crumb_seconds := 1.0  # to pick up or put down a crumb, scrap or body
## The Feed button lights up when piles + stores hold fewer crumbs than this.
var feed_below := 40
var waste_columns := 20  # the waste corner: this many surface columns at the right
# [jobs] (design §5.4)
var food_share := 1.0 / 3.0  # at most this share of the workers carry food
var waste_carriers := 3  # at most this many carry scraps and bodies
## Chance a free worker passes over a job (carrying food or waste) for a
## lower one, so the colony doesn't all rush to one thing.
var skip_chance := 0.1
var nurse_share := 0.25  # at most this share of the workers nurse (move or feed young)
# [young] (design §5.3)
var clutch_min := 4  # eggs in one clutch, picked at random between
var clutch_max := 6
var clutch_minutes := 20.0  # the queen lays at most this often
var egg_minutes := 10.0  # an egg hatches into a larva after this long
var larva_minutes := 20.0  # a fed larva becomes an adult after this long
## The colony's limit: queen, workers, drones, eggs and larvae.
var max_colony := 60
## Chance a larva becomes a drone, once there are drone_from_workers workers
## and fewer than max_drones drones.
var drone_chance := 0.1
var drone_from_workers := 30
var max_drones := 3
## A second brood chamber is planned once the first holds this many young.
var second_brood_at := 12
var max_brood_chambers := 2
# [aging] (design §5.3, §5.6)
var worker_hours := 16.0  # a worker lives this long as an adult (+-life_jitter)
var drone_hours := 4.0  # a drone lives this long (+-life_jitter)
var life_jitter := 0.2  # lifespans vary by up to this share either way
## Start workers have a random age up to this share of their lifespan.
var start_age_max := 0.6
## The colony never drops below this many workers: one at its limit waits.
var keep_workers := 5
## The Clean button lights up at this many bodies (lying, carried or in the
## waste corner).
var clean_at := 10
# [trouble] (design §5.6)
## Dirty at this many bodies (lying, carried or in the waste corner).
var dirty_at := 15
## Hungry after this long with no food anywhere (piles, stores, carried crumbs).
var hungry_hours := 2.0
## While dirty or hungry (never added up): ants walk at this share of their
## speed, workers and drones age this many times as fast, the queen doesn't lay.
var trouble_speed := 0.7
var trouble_aging := 1.5
# [drones] (design §5.3) heights are in cells above the soil line
## After each rest, a drone flies with this chance (otherwise it walks
## somewhere on the surface and rests again).
var fly_chance := 0.4
var fly_speed := 8.0  # cells per second (x the trouble speed)
var fly_loops_min := 1  # laps of one oval per flight
var fly_loops_max := 3
var sky_low := 20  # loops stay between these heights
var sky_high := 45
var loop_min_width := 20  # size of one oval, in cells
var loop_max_width := 60
var loop_min_height := 6
var loop_max_height := 20
var sky_margin := 4  # loops keep this many cells from the side glass
# [behaviors] small behaviors (design §5.4)
## Chance two walking ants meeting head-on (within greet_distance cells) stop
## and touch antennae for greet_seconds (at most Farm.GREET_MAX_SECONDS). One
## roll per meeting; the same pair not again within greet_repeat_seconds, one
## ant not again within greet_ant_seconds after its last greeting.
var greet_chance := 0.3
var greet_seconds := 1.0
var greet_repeat_seconds := 30.0
var greet_ant_seconds := 10.0
var greet_distance := 7.0
## Chance an idle ant starting a rest cleans its antennae and legs, for
## clean_min_seconds to clean_max_seconds (cut to fit inside the rest).
var clean_chance := 0.25
var clean_min_seconds := 3.0
var clean_max_seconds := 6.0
# [view] (art/SPEC.md §4.2) how ants turn on screen; the sim never reads these
## An ant turns to a new facing only after moving that way this long (seconds
## of farm time), so stair-step routes and short shuffles don't flicker.
var turn_seconds := 0.3
## Its heading is its movement averaged over about this long, so a stair-step
## route reads as a diagonal.
var turn_smooth_seconds := 0.15

## Defaults overridden by the file at `path`. A missing or broken file just
## gives the defaults (with a warning), so the app always starts.
static func from_file(path: String) -> TuningValues:
	var t := TuningValues.new()
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK:
		push_warning("TuningValues: can't read %s (error %d); using defaults" % [path, err])
		return t
	for section: String in KEYS:
		for key: String in KEYS[section]:
			if cfg.has_section_key(section, key):
				var current = t.get(key)
				t.set(key, type_convert(cfg.get_value(section, key), typeof(current)))
	return t
