[CmdletBinding()]
param([Parameter(Mandatory)][string]$BundleRoot,[switch]$Apply)
$ErrorActionPreference='Stop'
$base=$BundleRoot
$src=Join-Path $base 'config'
$profile=[Environment]::GetFolderPath('UserProfile')
$parent=Join-Path $profile '.config'
$target=Join-Path $parent 'yasb'
function Assert-NoReparse([string]$p) {
    while($p) {
        if((Test-Path -LiteralPath $p) -and ((Get-Item -Force -LiteralPath $p).Attributes -band [IO.FileAttributes]::ReparsePoint)){
            throw 'A linked directory is not supported.'
        }
        $p=Split-Path -Parent $p
    }
}
Assert-NoReparse $src
Assert-NoReparse $parent
$existing=Test-Path -LiteralPath $target
Assert-NoReparse $target
if($existing -and !(Test-Path -LiteralPath $target -PathType Container)){throw 'Not a YASB profile directory.'}
$inventory=Get-Content -Raw -LiteralPath (Join-Path $base 'SHA256SUMS.json') | ConvertFrom-Json
$files=@()
foreach($item in $inventory.PSObject.Properties){
    if(!$item.Name.StartsWith('config/',[StringComparison]::Ordinal)){continue}
    $rel=$item.Name.Substring(7)
    if($rel -notmatch '^(?:config\.yaml|(?:widgets|themes|layouts)/[A-Za-z0-9._/-]+)$' -or
       $rel.Split('/') -contains '.' -or $rel.Split('/') -contains '..' -or
       $rel.Split('/') -contains '' -or $item.Value -notmatch '^[a-f0-9]{64}$'){
        throw 'Unsupported release inventory entry.'
    }
    $file=Join-Path $src $rel
    Assert-NoReparse $file
    $leaf=Get-Item -LiteralPath $file
    if($leaf.PSIsContainer -or $leaf.Length -gt 10MB -or (Get-FileHash -LiteralPath $file).Hash -ne $item.Value){throw 'Package integrity check failed.'}
    $files+=@{Rel=$rel;Src=$file;Hash=$item.Value;Size=$leaf.Length}
}
if(!$files.Count -or $files.Count -gt 4096 -or (($files | Measure-Object -Property Size -Sum).Sum -gt 64MB)){throw 'Invalid installer inventory size.'}
$seen=@{}
foreach($f in $files){if($seen.ContainsKey($f.Rel)){throw 'Duplicate path.'};$seen[$f.Rel]=$true}
if(!$seen.ContainsKey('config.yaml')){throw 'Missing clean configuration template.'}
$required=Get-Content -LiteralPath (Join-Path $base 'REQUIRED-HELPERS.txt')
foreach($helper in $required){
    if(!$seen.ContainsKey($helper)){throw 'Native helpers are missing from this source archive; build a distribution first (BUILD.md).'}
}

"Verified $($files.Count) files. Destination: $target"
if($existing){
    $widgetRoot=Join-Path $target 'widgets'
    Assert-NoReparse $widgetRoot
    $groups=@($files | Where-Object {$_.Rel -match '^widgets/ruvez\.[a-z0-9]+/'} | Group-Object { $_.Rel.Split('/')[1] })
    $new=@()
    foreach($group in $groups){
        $dest=Join-Path $widgetRoot $group.Name
        Assert-NoReparse $dest
        if(Test-Path -LiteralPath $dest){
            foreach($item in $group.Group){
                $candidate=Join-Path $target $item.Rel
                Assert-NoReparse $candidate
                if(!(Test-Path -LiteralPath $candidate -PathType Leaf) -or
                  (Get-FileHash -LiteralPath $candidate).Hash -ne $item.Hash){
                    throw "Existing $($group.Name) differs; nothing installed. Back it up and move it aside before retrying."
                }
            }
        } else { $new+=$group }
    }
    "Existing profile, add-only: $($new.Name -join ', '). Config, prefs, themes, layouts and old widgets stay unchanged."
    if(!$Apply -or !$new.Count){return}
    if(Get-Process -Name yasb -ErrorAction SilentlyContinue){throw 'Close YASB before installation.'}
    [void][IO.Directory]::CreateDirectory($widgetRoot)
    $stage=Join-Path $target ('.ruvez-add-'+[Guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($stage)
    foreach($group in $new){
        foreach($item in $group.Group){
            $relative=$item.Rel.Substring(8)
            $to=Join-Path $stage $relative
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent $to))
            Copy-Item -LiteralPath $item.Src -Destination $to
            if((Get-FileHash -LiteralPath $to).Hash -ne $item.Hash){throw 'Staging failed; current profile untouched.'}
        }
    }
    $installed=@()
    try {
        foreach($group in $new){
            $source=Join-Path $stage $group.Name
            $dest=Join-Path $widgetRoot $group.Name
            Assert-NoReparse $dest
            [IO.Directory]::Move($source,$dest)
            $installed+=$group.Name
        }
    } catch {
        foreach($name in $installed){
            [IO.Directory]::Move((Join-Path $widgetRoot $name),(Join-Path $stage $name))
        }
        throw
    }
    Remove-Item -LiteralPath $stage
    'Installed add-only. Select the new IDs manually using the README. Old widgets were not removed.'
    return
}
if(!$Apply){'Preview only. Use -Apply after reviewing the trusted release package.';return}
if(Get-Process -Name yasb -ErrorAction SilentlyContinue){throw 'Close YASB before installation.'}
[void][IO.Directory]::CreateDirectory($parent)
Assert-NoReparse $parent
$staged=Join-Path $parent ('.yasb-install-'+[Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($staged)
foreach($f in $files){
    $to=Join-Path $staged $f.Rel
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $to))
    Copy-Item -LiteralPath $f.Src -Destination $to
    if((Get-FileHash -LiteralPath $to).Hash -ne $f.Hash){throw 'Staging copy verification failed; active profile untouched.'}
}
if(Test-Path -LiteralPath $target){throw 'Target was created during staging; active profile untouched.'}
[IO.Directory]::Move($staged,$target)
'Installed. Start the official YASB v3 application manually.'
