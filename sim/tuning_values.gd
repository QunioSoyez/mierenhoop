class_name TuningValues
extends RefCounted
## Every size, balance and feel number (design §5). The built-in values below
## are the defaults; from_file() overrides any that tuning.cfg sets. Property
## names match the keys in tuning.cfg, grouped by the sections in KEYS.

const KEYS := {
	farm = ["art_width", "art_height", "scale", "soil_width", "soil_height", "max_mound"],
	ants = ["worker_width", "worker_height", "queen_width", "queen_height",
		"drone_width", "drone_height", "worker_speed", "queen_speed",
		"rest_min_seconds", "rest_max_seconds"],
	tunnels = ["tunnel_width", "chamber_width", "chamber_height", "tunnel_gap",
		"join_chance", "wall_cost", "max_connector_points"],
	colony = ["start_workers"],
	digging = ["open_base", "open_per_ant", "open_max_share", "digger_share",
		"dig_seconds", "pellet_seconds", "drop_min_cells", "drop_max_cells"],
	refilling = ["fill_seconds", "refill_minutes", "refill_jitter", "refill_at_share",
		"use_half_life_minutes"],
}

# [farm]
var art_width := 256
var art_height := 176
var scale := 3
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
# [digging] open space aims for open_base + open_per_ant per adult, capped
var open_base := 600
var open_per_ant := 80
var open_max_share := 0.25
## At most this share of the workers dig or refill at once (never under 1).
var digger_share := 1.0 / 3.0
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
