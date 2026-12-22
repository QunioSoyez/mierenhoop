#pragma once
// MierWin: the few Windows calls Mierenhoop needs that Godot can't do (design §7). From
// Duizendpoot's DuizWin. GDScript makes one with ClassDB.instantiate("MierWin") only if the
// class exists, so the app still runs (with these features off) when the DLL is missing.
// Windows are passed as their handle (hwnd) in a whole number; 0 = none.

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/string.hpp>

namespace godot {

class MierWin : public RefCounted {
	GDCLASS(MierWin, RefCounted)

protected:
	static void _bind_methods();

public:
	MierWin();
	~MierWin();

	// "Tool window" style on a window: no taskbar button, no Alt+Tab entry.
	bool set_tool_window(int64_t hwnd);
	// Always on top, on or off, without moving, resizing or focusing the window. The windows
	// it owns (the control panel) go along. True if Windows did it.
	bool set_on_top(int64_t hwnd, bool on);
	bool is_on_top(int64_t hwnd);
	// Puts a window right under `app`, another app's window. It stops being on top, unless
	// `app` is on top itself; set_on_top(hwnd, true) brings it back.
	bool put_behind(int64_t hwnd, int64_t app);
	// True if window a is somewhere above window b.
	bool is_above(int64_t a, int64_t b);

	// True if this is the only running copy that uses `name` (until this copy quits).
	bool claim_single_instance(const String &name);
	// For the second copy, after a claim that failed: tells the first one, and lets it
	// come to the front.
	bool call_first_copy();
	// For the first copy, once per frame: did a second one call since the last time?
	bool take_call();

	// The window in use now: "id" (0 = none), "ours" (this app's own), "same_monitor" (as
	// hwnd) and "full_screen" (another app's, covering all of hwnd's monitor).
	Dictionary front_window(int64_t hwnd);
	// True if `app` (still) covers all of hwnd's monitor and isn't minimized or hidden.
	bool is_full_screen(int64_t app, int64_t hwnd);

	// HKCU ...\CurrentVersion\Run value (Start with Windows). "" = not set.
	String get_run_value(const String &name);
	// Sets it; an empty command removes it.
	bool set_run_value(const String &name, const String &command);

private:
	void *mutex = nullptr;
	void *call = nullptr;  // the event a second copy sets
};

} // namespace godot
