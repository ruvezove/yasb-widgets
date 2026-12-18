param(
    [ValidateSet('Standard','Administrator')] [string]$Mode='Standard',
    [switch]$PlanOnly
)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$binary=Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::System)) 'cmd.exe'
if (!(Test-Path -LiteralPath $binary -PathType Leaf)) { 'missing'; exit 1 }
$launch=[Diagnostics.ProcessStartInfo]::new()
$launch.FileName=$binary
$launch.Arguments='/D'
$launch.WorkingDirectory=[Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
$launch.UseShellExecute=$true
if($Mode -eq 'Administrator'){ $launch.Verb='runas' }
if($PlanOnly){
    [pscustomobject]@{exe=$launch.FileName;arguments=$launch.Arguments;verb=$launch.Verb;useShellExecute=$launch.UseShellExecute} | ConvertTo-Json -Compress
    exit 0
}
try {
    $process=[Diagnostics.Process]::Start($launch)
    if($process){$process.Dispose(); 'started'}
    else {'failed'; exit 1}
} catch [System.ComponentModel.Win32Exception] {
    if($_.Exception.NativeErrorCode -eq 1223){'cancelled'; exit 2}
    'failed'; exit 1
} catch {
    'failed'; exit 1
}
