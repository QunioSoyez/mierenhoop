#include "mier_win.h"

#include <godot_cpp/core/class_db.hpp>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <cwchar>
#include <string>
#endif

using namespace godot;

#ifdef _WIN32
namespace {

const wchar_t *RUN_KEY = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
const UINT ONLY_ORDER = SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE;

HWND window(int64_t hwnd) {
	return reinterpret_cast<HWND>(static_cast<intptr_t>(hwnd));
}

// Godot String -> UTF-16 (wchar_t is 16-bit on Windows).
std::wstring wide(const String &s) {
	Char16String u = s.utf16();
	return std::wstring(reinterpret_cast<const wchar_t *>(u.get_data()));
}

bool is_ours(HWND h) {
	DWORD pid = 0;
	GetWindowThreadProcessId(h, &pid);
	return pid == GetCurrentProcessId();
}

bool is_desktop(HWND h) {
	if (h == GetShellWindow() || h == GetDesktopWindow()) {
		return true;
	}
	wchar_t cls[64] = {};
	GetClassNameW(h, cls, 64);
	return wcscmp(cls, L"Progman") == 0 || wcscmp(cls, L"WorkerW") == 0;
}

// Another app's window that covers the whole monitor. A maximized window counts only if it
// fits exactly: Chrome (F11) and others keep the "maximized" flag while full-screen, but a
// really maximized window hangs a few px off the edges (its hidden borders). This also
// keeps a maximized window from counting when the taskbar is set to auto-hide.
bool covers(HWND app, HMONITOR monitor) {
	if (!IsWindow(app) || !IsWindowVisible(app) || IsIconic(app) || is_ours(app) || is_desktop(app)) {
		return false;
	}
	MONITORINFO mi = {};
	mi.cbSize = sizeof(mi);
	RECT r;
	if (!GetMonitorInfoW(monitor, &mi) || !GetWindowRect(app, &r)) {
		return false;
	}
	const RECT &m = mi.rcMonitor;
	if (IsZoomed(app)) {
		return EqualRect(&r, &m) != 0;
	}
	return r.left <= m.left && r.top <= m.top && r.right >= m.right && r.bottom >= m.bottom;
}

} // namespace
#endif

void MierWin::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_tool_window", "hwnd"), &MierWin::set_tool_window);
	ClassDB::bind_method(D_METHOD("set_on_top", "hwnd", "on"), &MierWin::set_on_top);
	ClassDB::bind_method(D_METHOD("is_on_top", "hwnd"), &MierWin::is_on_top);
	ClassDB::bind_method(D_METHOD("put_behind", "hwnd", "app"), &MierWin::put_behind);
	ClassDB::bind_method(D_METHOD("is_above", "a", "b"), &MierWin::is_above);
	ClassDB::bind_method(D_METHOD("claim_single_instance", "name"), &MierWin::claim_single_instance);
	ClassDB::bind_method(D_METHOD("call_first_copy"), &MierWin::call_first_copy);
	ClassDB::bind_method(D_METHOD("take_call"), &MierWin::take_call);
	ClassDB::bind_method(D_METHOD("front_window", "hwnd"), &MierWin::front_window);
	ClassDB::bind_method(D_METHOD("is_full_screen", "app", "hwnd"), &MierWin::is_full_screen);
	ClassDB::bind_method(D_METHOD("get_run_value", "name"), &MierWin::get_run_value);
	ClassDB::bind_method(D_METHOD("set_run_value", "name", "command"), &MierWin::set_run_value);
}

MierWin::MierWin() {}

MierWin::~MierWin() {
#ifdef _WIN32
	if (call) {
		CloseHandle(static_cast<HANDLE>(call));
	}
	if (mutex) {
		CloseHandle(static_cast<HANDLE>(mutex));
	}
#endif
}

bool MierWin::set_tool_window(int64_t hwnd) {
#ifdef _WIN32
	HWND h = window(hwnd);
	if (!IsWindow(h)) {
		return false;
	}
	LONG_PTR before = GetWindowLongPtrW(h, GWL_EXSTYLE);
	// The taskbar only re-checks the style when a window is shown: hide -> change -> show.
	ShowWindow(h, SW_HIDE);
	SetWindowLongPtrW(h, GWL_EXSTYLE, (before | WS_EX_TOOLWINDOW) & ~static_cast<LONG_PTR>(WS_EX_APPWINDOW));
	ShowWindow(h, SW_SHOWNOACTIVATE);
	LONG_PTR after = GetWindowLongPtrW(h, GWL_EXSTYLE);
	return (after & WS_EX_TOOLWINDOW) != 0;
#else
	return false;
#endif
}

bool MierWin::set_on_top(int64_t hwnd, bool on) {
#ifdef _WIN32
	return SetWindowPos(window(hwnd), on ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0, ONLY_ORDER) != 0;
#else
	return false;
#endif
}

bool MierWin::is_on_top(int64_t hwnd) {
#ifdef _WIN32
	return (GetWindowLongPtrW(window(hwnd), GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
#else
	return false;
#endif
}

bool MierWin::put_behind(int64_t hwnd, int64_t app) {
#ifdef _WIN32
	// Windows reads 0 and the numbers near it as "top" and "bottom", not as a window.
	if (!IsWindow(window(app))) {
		return false;
	}
	return SetWindowPos(window(hwnd), window(app), 0, 0, 0, 0, ONLY_ORDER) != 0;
#else
	return false;
#endif
}

bool MierWin::is_above(int64_t a, int64_t b) {
#ifdef _WIN32
	for (HWND h = window(a); IsWindow(h); h = GetWindow(h, GW_HWNDNEXT)) {
		if (h == window(b)) {
			return a != b;
		}
	}
#endif
	return false;
}

bool MierWin::claim_single_instance(const String &name) {
#ifdef _WIN32
	if (mutex) {
		return true;
	}
	std::wstring n = L"Local\\" + wide(name);
	// The event first, so it's there for any copy that finds the mutex taken. Both copies
	// end up with the same one.
	if (!call) {
		call = CreateEventW(nullptr, FALSE, FALSE, (n + L".Call").c_str());
	}
	HANDLE m = CreateMutexW(nullptr, FALSE, n.c_str());
	if (m == nullptr) {
		return true;  // couldn't check: don't block the app
	}
	if (GetLastError() == ERROR_ALREADY_EXISTS) {
		CloseHandle(m);
		return false;
	}
	mutex = m;
	return true;
#else
	return true;
#endif
}

bool MierWin::call_first_copy() {
#ifdef _WIN32
	if (mutex || !call) {
		return false;
	}
	// Windows only lets the app in use hand over the front. This copy was just started by
	// the user, so it may pass that on.
	AllowSetForegroundWindow(ASFW_ANY);
	return SetEvent(static_cast<HANDLE>(call)) != 0;
#else
	return false;
#endif
}

bool MierWin::take_call() {
#ifdef _WIN32
	// Looking also resets it. Only the first copy may, or the second would take its own call.
	return mutex && call && WaitForSingleObject(static_cast<HANDLE>(call), 0) == WAIT_OBJECT_0;
#else
	return false;
#endif
}

Dictionary MierWin::front_window(int64_t hwnd) {
	Dictionary d;
	d["id"] = 0;
	d["ours"] = false;
	d["same_monitor"] = false;
	d["full_screen"] = false;
#ifdef _WIN32
	HWND front = GetForegroundWindow();
	if (front != nullptr) {
		HMONITOR monitor = MonitorFromWindow(window(hwnd), MONITOR_DEFAULTTONEAREST);
		d["id"] = static_cast<int64_t>(reinterpret_cast<intptr_t>(front));
		d["ours"] = is_ours(front);
		d["same_monitor"] = MonitorFromWindow(front, MONITOR_DEFAULTTONEAREST) == monitor;
		d["full_screen"] = covers(front, monitor);
	}
#endif
	return d;
}

bool MierWin::is_full_screen(int64_t app, int64_t hwnd) {
#ifdef _WIN32
	return covers(window(app), MonitorFromWindow(window(hwnd), MONITOR_DEFAULTTONEAREST));
#else
	return false;
#endif
}

String MierWin::get_run_value(const String &name) {
#ifdef _WIN32
	HKEY key;
	if (RegOpenKeyExW(HKEY_CURRENT_USER, RUN_KEY, 0, KEY_QUERY_VALUE, &key) != ERROR_SUCCESS) {
		return String();
	}
	std::wstring n = wide(name);
	DWORD type = 0;
	DWORD bytes = 0;
	String out;
	if (RegQueryValueExW(key, n.c_str(), nullptr, &type, nullptr, &bytes) == ERROR_SUCCESS && type == REG_SZ && bytes > 0) {
		std::wstring buf(bytes / sizeof(wchar_t) + 1, L'\0');
		if (RegQueryValueExW(key, n.c_str(), nullptr, &type, reinterpret_cast<LPBYTE>(&buf[0]), &bytes) == ERROR_SUCCESS) {
			out = String(buf.c_str());
		}
	}
	RegCloseKey(key);
	return out;
#else
	return String();
#endif
}

bool MierWin::set_run_value(const String &name, const String &command) {
#ifdef _WIN32
	HKEY key;
	if (RegCreateKeyExW(HKEY_CURRENT_USER, RUN_KEY, 0, nullptr, 0, KEY_SET_VALUE, nullptr, &key, nullptr) != ERROR_SUCCESS) {
		return false;
	}
	std::wstring n = wide(name);
	LONG res;
	if (command.is_empty()) {
		res = RegDeleteValueW(key, n.c_str());
		if (res == ERROR_FILE_NOT_FOUND) {
			res = ERROR_SUCCESS;
		}
	} else {
		std::wstring c = wide(command);
		res = RegSetValueExW(key, n.c_str(), 0, REG_SZ, reinterpret_cast<const BYTE *>(c.c_str()),
				static_cast<DWORD>((c.size() + 1) * sizeof(wchar_t)));
	}
	RegCloseKey(key);
	return res == ERROR_SUCCESS;
#else
	return false;
#endif
}
