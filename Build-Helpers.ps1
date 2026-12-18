param([Parameter(Mandatory)][string]$Out)
$ErrorActionPreference='Stop'
$Out=[IO.Path]::GetFullPath($Out)
if(Test-Path -LiteralPath $Out){throw 'Choose an unused output directory.'}
$csc=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$winmd=Join-Path $env:WINDIR 'System32\WinMetadata'
$facade=Join-Path (Split-Path $csc) 'Facades' 
$runtime=Join-Path (Split-Path $csc) 'System.Runtime.WindowsRuntime.dll'
$refs=@('System.Drawing.dll','System.Windows.Forms.dll','System.Management.dll','System.Numerics.dll','System.Web.Extensions.dll')
$map=[ordered]@{
 'ruvez.batteries'=@('WatchDevice')
 'ruvez.clipboard'=@('History')
 'ruvez.controlcenter'=@('ControlCenterWindows','InternalScreen','KeepDisplayLit')
 'ruvez.drives'=@('Smart','WatchDevice')
 'ruvez.msu2'=@('Screen','VirtualPanel')
 'ruvez.music'=@('Rating')
 'ruvez.navigation'=@('KillerWindows','NavigationBridge','SyncHost')
 'ruvez.powermenu'=@('Ambient')
 'ruvez.shared'=@('PhonePowerRegistry','WatchDevice')
 'ruvez.shortcuts'=@('ModifierTap','WatchDevice')
 'ruvez.usb'=@('Devices')
}
foreach($group in $map.Keys){
 $source=Join-Path $PSScriptRoot "config/widgets/$group"
 $dest=Join-Path $Out $group
 [void][IO.Directory]::CreateDirectory($dest)
 foreach($name in $map[$group]){
  $files=@(Join-Path $source "$name.cs")
  if($name -eq 'Screen'){
    $files=@('Screen','Dashboard','Microphone','MusicDepthPage','MusicOrbitWave','MusicRetroPage','MusicSpectrum','MusicTrailsPage','Sensors','SpectrumTerrainPage','VisualiserPage') | ForEach-Object {Join-Path $source "$_.cs"}
  }
  $references=$refs
  if($name -in @('History','ControlCenterWindows')){
   $references+=@($runtime, (Join-Path $env:WINDIR 'Microsoft.NET\assembly\GAC_MSIL\System.Runtime\v4.0_4.0.0.0__b03f5f7f11d50a3a\System.Runtime.dll'))
   $references+=@(Get-ChildItem -LiteralPath $winmd -Filter '*.winmd' | Select-Object -ExpandProperty FullName)
  }
  $argsCsc=@('/nologo','/optimize+','/target:exe','/platform:x64',("/out:"+ (Join-Path $dest "$name.exe")))
  $argsCsc+=@($references | ForEach-Object {"/reference:$_"})
  if($name -eq 'NavigationBridge'){ $argsCsc+='/main:NavigationBridge'; $files+=(Join-Path $source 'InternalScreen.cs') }
  & $csc @argsCsc @files
  if($LASTEXITCODE){throw "Compile failed: $group/$name"}
 }
}
