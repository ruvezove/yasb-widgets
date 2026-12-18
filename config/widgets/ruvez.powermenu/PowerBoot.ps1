[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('Restart','Recovery','Firmware','Shutdown','ForcedShutdown','Probe')]
    [string]$Action,
    [switch]$PlanOnly
)

function Get-LocalFirmware {
    try {
        if (-not ('RuveYasbFirmwareProbe' -as [type])) {
            Add-Type -ErrorAction Stop -TypeDefinition @"
using System.Runtime.InteropServices;
public static class RuveYasbFirmwareProbe {
    [DllImport("kernel32.dll", ExactSpelling = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool GetFirmwareType(out uint firmwareType);
}
"@
        }
        [uint32]$kind = 0
        if ([RuveYasbFirmwareProbe]::GetFirmwareType([ref]$kind)) {
            if ($kind -eq 2) { return 'uefi' }
            if ($kind -eq 1) { return 'bios' }
        }
    } catch {}
    return 'unknown'
}

function Get-BootResult([int]$Code) {
    if ($Code -eq 0) { return 'ok' }
    if ($Code -eq 1223) { return 'cancelled' }
    if ($Code -in 5,65,740,1260,1314) { return 'denied' }
    return 'failed'
}

$command = [IO.Path]::Combine([Environment]::SystemDirectory,'shutdown.exe')
$arguments = @()
$verb = $null
$requireFirmware = $null
switch ($Action) {
    'Restart'        { $arguments = @('/r','/t','0') }
    'Recovery'       { $arguments = @('/r','/o','/t','0') }
    'Firmware'       { $arguments = @('/r','/fw','/t','0'); $verb='runas'; $requireFirmware='uefi' }
    'Shutdown'       { $arguments = @('/s','/t','0') }
    'ForcedShutdown' { $arguments = @('/s','/f','/t','0') }
    'Probe'          { $command = $null }
}
if ($PlanOnly) {
    ConvertTo-Json -InputObject ([ordered]@{
        action=$Action; command=$command; arguments=$arguments; verb=$verb; requireFirmware=$requireFirmware
    }) -Compress
    return
}
if ($Action -eq 'Probe') { Get-LocalFirmware; return }
if ($requireFirmware -and (Get-LocalFirmware) -ne $requireFirmware) { 'unsupported'; return }

$child = $null
try {
    if (-not [IO.File]::Exists($command)) { 'failed'; return }
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $command
    $start.Arguments = ($arguments -join ' ')
    $start.WorkingDirectory = [Environment]::SystemDirectory
    $start.WindowStyle = [Diagnostics.ProcessWindowStyle]::Hidden
    $start.UseShellExecute = ($verb -eq 'runas')
    if ($start.UseShellExecute) {
        $start.Verb = $verb
    } else {
        $start.CreateNoWindow = $true
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
    }
    $child = [Diagnostics.Process]::Start($start)
    if ($null -eq $child) { 'failed'; return }
    if (!$start.UseShellExecute) {
        [void]$child.StandardOutput.ReadToEndAsync()
        [void]$child.StandardError.ReadToEndAsync()
    }
    if ($child.WaitForExit(7000)) { Get-BootResult $child.ExitCode }
    else { 'failed' }
} catch {
    $cause = $_.Exception
    while ($cause -and $cause -isnot [ComponentModel.Win32Exception]) { $cause = $cause.InnerException }
    if ($cause) { Get-BootResult $cause.NativeErrorCode } else { 'failed' }
} finally {
    if ($child) { $child.Dispose() }
}

