param(
 [Parameter(Mandatory)][ValidateSet('stage','apply','recover')][string]$Mode,
 [ValidateRange(0,2147483647)][int]$Sequence=0
)
$ErrorActionPreference='Stop'
try{
 $policy=Join-Path $env:USERPROFILE '.config\ruvez-yasb-update\python-path.txt'
 if(!(Test-Path -LiteralPath $policy -PathType Leaf)){throw 'No local signing policy.'}
 for($p=$policy;$p;$p=Split-Path -Parent $p){
  if((Get-Item -Force -LiteralPath $p).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked policy refused.'}
 }
 $entry=Get-Item -LiteralPath $policy
 if($entry.Length -gt 2048){throw 'Bad local runtime path.'}
 $python=(Get-Content -LiteralPath $policy -Raw).Trim()
 if($python -notmatch '^[A-Za-z]:\\[^:*?"<>|]+\\python\.exe$' -or
    !(Test-Path -LiteralPath $python -PathType Leaf)){throw 'Use an explicit trusted Python path.'}
 for($p=$python;$p;$p=Split-Path -Parent $p){
  if((Get-Item -Force -LiteralPath $p).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked Python runtime refused.'}
 }
 $script=Join-Path $PSScriptRoot 'SignedChannel.py'
 $env:PYTHONUTF8='1'
 # -E ignores PYTHON* configuration; explicit -X UTF-8 and -B avoid side effects.
 & $python -E -s -B -X utf8 $script $Mode --sequence $Sequence
 exit $LASTEXITCODE
}catch{
 '{"ok":false,"error":"Сначала настройте доверенный ключ и локальный Python по BUILD.md."}'
 exit 2
}
