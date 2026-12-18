# Stopgap until the Windows extension (Phase 4): gives a window the Windows "tool
# window" style so it has no taskbar button and no Alt+Tab entry. Called by
# main.gd with the Godot main window's handle. Copied from spike\set_tool_window.ps1.
param([Parameter(Mandatory = $true)][Int64]$Hwnd)

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class DzWin {
    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")]
    public static extern IntPtr GetWindowLongPtr(IntPtr h, int index);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")]
    public static extern IntPtr SetWindowLongPtr(IntPtr h, int index, IntPtr value);
    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr h, int cmd);
}
"@

$h = [IntPtr]$Hwnd
$GWL_EXSTYLE = -20
$WS_EX_TOOLWINDOW = 0x80
$WS_EX_APPWINDOW = 0x40000

$before = [DzWin]::GetWindowLongPtr($h, $GWL_EXSTYLE).ToInt64()
# The taskbar only re-checks the style when a window is shown, so hide -> change -> show.
[void][DzWin]::ShowWindow($h, 0)          # SW_HIDE
$new = ($before -bor $WS_EX_TOOLWINDOW) -band (-bnot $WS_EX_APPWINDOW)
[void][DzWin]::SetWindowLongPtr($h, $GWL_EXSTYLE, [IntPtr]$new)
[void][DzWin]::ShowWindow($h, 4)          # SW_SHOWNOACTIVATE
$after = [DzWin]::GetWindowLongPtr($h, $GWL_EXSTYLE).ToInt64()
"exstyle before: 0x{0:X}  after: 0x{1:X}" -f $before, $after
