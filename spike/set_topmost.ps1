# THROWAWAY Phase 0 spike helper: switches the farm window's "always on top" with a
# direct Windows call (SetWindowPos), because Godot's own switch froze the window.
# Called by window_test.gd. The real app will do this in its Windows extension.
#   -Mode on | off      set it once
#   -Mode flip          switch it -Count times, -DelayMs apart
param(
    [Parameter(Mandatory = $true)][Int64]$Hwnd,
    [Parameter(Mandatory = $true)][ValidateSet("on", "off", "flip")][string]$Mode,
    [int]$Count = 20,
    [int]$DelayMs = 500
)

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class MhTop {
    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")]
    public static extern IntPtr GetWindowLongPtr(IntPtr h, int index);
    [DllImport("user32.dll")]
    public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
}
"@

$h = [IntPtr]$Hwnd
$GWL_EXSTYLE = -20
$WS_EX_TOPMOST = 0x8
$FLAGS = 0x13  # SWP_NOSIZE | SWP_NOMOVE | SWP_NOACTIVATE

function Test-Top { ([MhTop]::GetWindowLongPtr($h, $GWL_EXSTYLE).ToInt64() -band $WS_EX_TOPMOST) -ne 0 }
function Set-Top([bool]$on) {
    $after = if ($on) { [IntPtr](-1) } else { [IntPtr](-2) }  # HWND_TOPMOST / HWND_NOTOPMOST
    [void][MhTop]::SetWindowPos($h, $after, 0, 0, 0, 0, $FLAGS)
}

if ($Mode -eq "flip") {
    for ($i = 0; $i -lt $Count; $i++) {
        Set-Top (-not (Test-Top))
        Start-Sleep -Milliseconds $DelayMs
    }
} else {
    Set-Top ($Mode -eq "on")
}
"now on top: $(Test-Top)"
