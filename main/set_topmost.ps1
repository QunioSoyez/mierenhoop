# Stopgap until the Windows extension (Phase 4 step 4): switches the farm window's
# "always on top" with a direct Windows call (SetWindowPos), because Godot's own
# switch freezes the window. Called by main.gd. From spike\set_topmost.ps1.
param(
    [Parameter(Mandatory = $true)][Int64]$Hwnd,
    [Parameter(Mandatory = $true)][ValidateSet("on", "off")][string]$Mode
)

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class MhTop {
    [DllImport("user32.dll")]
    public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
}
"@

$after = if ($Mode -eq "on") { [IntPtr](-1) } else { [IntPtr](-2) }  # HWND_TOPMOST / HWND_NOTOPMOST
$FLAGS = 0x13  # SWP_NOSIZE | SWP_NOMOVE | SWP_NOACTIVATE
[void][MhTop]::SetWindowPos([IntPtr]$Hwnd, $after, 0, 0, 0, 0, $FLAGS)
