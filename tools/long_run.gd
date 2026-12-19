extends SceneTree
## Two-week long run (plan Phase 2 round 7, design §9), on demand, no window.
## A new farm runs with care (Feed and Clean pressed when they light up, once
## a farm minute) under the long-run checks in test\farm_checks.gd
## (ColonyWatch). One line per farm hour is printed and saved as a CSV, then a
## PASS/FAIL summary. Exit code 0 = pass, 1 = fail.
##
## From the repo root:
##   C:\games\GODOT\Godot_v4.6.2-stable_win64_console.exe --headless --path . -s res://tools/long_run.gd -- --seed 7 --days 14
## Options (all optional): --seed N (default 1), --days N (default 14),
## --hours N (instead of --days, for a quick try), --out FILE (default
## user://long_run_seed<N>.csv, in %APPDATA%\Mierenhoop).
## Uses the built-in tuning defaults, like the tests.

const Checks := preload("res://test/farm_checks.gd")
const HOUR := 36000  # steps
const MINUTE := 600  # steps
const CSV_HEADER := "hour,colony,workers,drones,eggs,larvae,food,bodies,scraps,open,target,trouble,problems,seconds"


func _init() -> void:
	var opts := _options(OS.get_cmdline_user_args())
	var seed_value: int = opts.get("seed", 1)
	var hours: int = opts.get("hours", opts.get("days", 14) * 24)
	var out: String = opts.get("out", "user://long_run_seed%d.csv" % seed_value)
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file == null:
		printerr("Can't write %s (error %d)" % [out, FileAccess.get_open_error()])
		quit(1)
		return
	file.store_line(CSV_HEADER)
	print("Long run: seed %d, %d hours (%.1f days), CSV %s" % [seed_value, hours, hours / 24.0, ProjectSettings.globalize_path(out)])
	var f := Farm.new(seed_value, TuningValues.new())
	var w := Checks.ColonyWatch.new(f, true)
	var t0 := Time.get_ticks_msec()
	var shown := 0  # problems printed so far
	for i in hours * HOUR:
		if i % MINUTE == 0:
			Checks.care(f)
		f.step()
		w.step()
		while shown < w.problems.size():
			print("  PROBLEM: " + w.problems[shown])
			shown += 1
		if (i + 1) % HOUR == 0:
			var secs := (Time.get_ticks_msec() - t0) / 1000.0
			print("%s  (%.0f s)" % [w.log[w.log.size() - 1], secs])
			file.store_line(_csv_row(f, (i + 1) / HOUR, w.problems.size(), secs))
			file.flush()
	w.finish()
	while shown < w.problems.size():
		print("  PROBLEM: " + w.problems[shown])
		shown += 1
	file.close()
	var passed := w.problems.is_empty()
	print("")
	print("%s: seed %d, %d hours in %.1f min" % ["PASS" if passed else "FAIL", seed_value, hours,
			(Time.get_ticks_msec() - t0) / 60000.0])
	print("  most in colony %d (limit %d), fewest workers %d (keep %d), worst open %.0f%% off target after hour %d" % [
			w.most_size, f.tuning.max_colony, w.fewest_workers, f.tuning.keep_workers,
			w.worst_open * 100.0, Checks.ColonyWatch.OPEN_FROM_HOUR])
	print("  queen %s, %d laid, %d grown up, %d died, %d crumbs fed, %d refills" % [
			"alive" if f.ants.has(f.queen) else "GONE", f.colony.laid, f.colony.grown,
			f.colony.died, f.colony.fed, Checks.retired_count(f)])
	if not passed:
		print("  %d problem(s), listed above (the first 13 at most)" % w.problems.size())
	quit(0 if passed else 1)


static func _csv_row(f: Farm, h: int, problems: int, secs: float) -> String:
	var eggs := 0
	for y in f.colony.young:
		if y.stage == &"egg":
			eggs += 1
	return "%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%s,%d,%.1f" % [h, f.colony_size(), f.worker_count(),
			f.drone_count(), eggs, f.colony.young.size() - eggs, f.colony.food(), f.body_count(),
			f.colony.scraps.size(), f.soil.open_count(), f.open_target(),
			Checks.ColonyWatch.trouble_word(f), problems, secs]


## --seed N, --days N, --hours N, --out FILE.
static func _options(args: PackedStringArray) -> Dictionary:
	var out := {}
	var i := 0
	while i < args.size() - 1:
		match args[i]:
			"--seed", "--days", "--hours":
				out[args[i].trim_prefix("--")] = args[i + 1].to_int()
			"--out":
				out["out"] = args[i + 1]
		i += 2 if args[i].begins_with("--") else 1
	return out
