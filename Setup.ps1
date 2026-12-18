param([switch]$Apply)
$ErrorActionPreference='Stop'
$worker=Join-Path $PSScriptRoot 'Setup.Worker.ps1'
if(!$Apply){& $worker -BundleRoot $PSScriptRoot; return}
# Disposable worker only. Never delete the source script or downloaded archive.
$temp=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
for($p=$temp;$p;$p=Split-Path -Parent $p){
 if((Get-Item -Force -LiteralPath $p).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Temporary path is linked.'}
}
$scratch=Join-Path $temp ('ruvez-setup-run-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($scratch)
$copy=Join-Path $scratch 'Setup.Worker.ps1'
[IO.File]::Copy($worker,$copy,$false)
$hash=(Get-FileHash -LiteralPath $worker).Hash
if((Get-FileHash -LiteralPath $copy).Hash -ne $hash){throw 'Setup worker copy did not verify.'}
& $copy -BundleRoot $PSScriptRoot -Apply
if(((Get-Item -Force -LiteralPath $scratch).Attributes -band [IO.FileAttributes]::ReparsePoint) -or
   ((Get-Item -Force -LiteralPath $copy).Attributes -band [IO.FileAttributes]::ReparsePoint) -or
   (Get-FileHash -LiteralPath $copy).Hash -ne $hash){
 throw 'Installed, but temporary worker changed; retained for inspection.'
}
Remove-Item -LiteralPath $copy
Remove-Item -LiteralPath $scratch
