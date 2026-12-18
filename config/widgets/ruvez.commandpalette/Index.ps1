param([string]$CheckPath, [string]$Kind, [string]$CheckChord, [switch]$ReadOnly)
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
if ($CheckChord) {
    if ($CheckChord -notmatch '^(?:ctrl\+|alt\+|win\+|shift\+){1,4}(?:[a-z0-9]|backslash|space|f(?:[1-9]|1[0-2]))$') {
        '-1'; return
    }
    $parts=$CheckChord.Split('+')
    $mods=0x4000
    foreach($part in $parts[0..($parts.Length-2)]){
        $mods=$mods -bor @{alt=1;ctrl=2;shift=4;win=8}[$part]
    }
    $key=$parts[-1]
    $vk = switch -Regex ($key) {
        '^[a-z0-9]$' { [int][char]::ToUpperInvariant([char]$key); break }
        '^space$' { 0x20; break }
        '^backslash$' { 0xdc; break }
        '^f[1-9][0-2]?$' { 0x6f+[int]$key.Substring(1); break }
    }
    if (!$vk) { '-1'; return }
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class CommandPaletteChord {
    [DllImport("user32.dll",SetLastError=true)] static extern bool RegisterHotKey(IntPtr wnd,int id,uint mod,uint vk);
    [DllImport("user32.dll",SetLastError=true)] static extern bool UnregisterHotKey(IntPtr wnd,int id);
    public static int Test(uint mod,uint vk){
        if(!RegisterHotKey(IntPtr.Zero,22815,mod,vk))return Marshal.GetLastWin32Error();
        UnregisterHotKey(IntPtr.Zero,22815);
        return 0;
    }
}
"@
    [CommandPaletteChord]::Test([uint32]$mods,[uint32]$vk)
    return
}
# No Shell COM resolution: parse link files without asking Explorer to contact their target.
$reader = Join-Path $PSScriptRoot 'PaletteIcon.cs'
function Use-LinkReader {
    if ('PaletteLinkMetadata' -as [type]) { return $true }
    try { Add-Type -Path $reader -ReferencedAssemblies 'System.Drawing','System' -ErrorAction Stop; return $true }
    catch { return $false }
}

$rows = [Collections.Generic.List[object]]::new()
$seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$directorySafe = @{}
$drives = @{}
$sha = [Security.Cryptography.SHA256]::Create()
$yasb = Join-Path $env:LOCALAPPDATA 'YASB'

function Get-FullLocal([string]$Path) {
    if ($Path -notmatch '^[A-Za-z]:[\\/]' -or $Path.Substring(2) -match '[\x00-\x1F:<>"|?*]') { return '' }
    try {
        $full = [IO.Path]::GetFullPath($Path)
        $volume = $full.Substring(0,3)
        if (!$drives.ContainsKey($volume)) {
            $d = [IO.DriveInfo]::new($volume)
            $drives[$volume] = ($d.DriveType -in 'Fixed','Removable') -and $d.IsReady
        }
        if ($drives[$volume]) { return $full }
    } catch {}
    return ''
}

function Test-PlainDirectory([string]$Path) {
    if (!$Path) {return $false}
    if ($directorySafe.ContainsKey($Path)) {return $directorySafe[$Path]}
    try {
        $parent = [IO.Path]::GetDirectoryName($Path.TrimEnd('\'))
        $attributes = [IO.File]::GetAttributes($Path)
        $safe = [bool]($attributes -band [IO.FileAttributes]::Directory) -and
            !($attributes -band [IO.FileAttributes]::ReparsePoint) -and
            (!$parent -or $parent -eq $Path -or (Test-PlainDirectory $parent))
    } catch { $safe = $false }
    $directorySafe[$Path] = $safe
    return $safe
}

function Get-PlainFile([string]$Path) {
    $path = Get-FullLocal $Path
    if (!$path) { return $null }
    try {
        if (!(Test-PlainDirectory ([IO.Path]::GetDirectoryName($path)))) { return $null }
        $item = [IO.FileInfo]::new($path)
        if ($item.Exists -and !($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $item }
    } catch {}
    return $null
}

if ($CheckPath) {
    if($Kind -eq 'folder'){
        if(Test-PlainDirectory (Get-FullLocal $CheckPath)){'ok'}else{'missing'}
    } elseif($Kind -eq 'shortcut') {
        $file=Get-PlainFile $CheckPath
        if (!$file -or $file.Extension -ne '.lnk' -or !(Use-LinkReader)) {'missing'; return}
        $meta=[PaletteLinkMetadata]::Read($file.FullName)
        if (!$meta) {'missing'}
        elseif($meta.NetworkTarget -or $meta.RunAsOtherUser) {'restricted'}
        else {'ok'}
    } else {'missing'}
    return
}
if (!(Use-LinkReader)) { $reader = '' }

function Get-Digest([string]$Text) {
    return [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))).Replace('-','')
}

function Get-PortableRoots {
    $letters=@{}
    foreach ($drive in [IO.DriveInfo]::GetDrives()) {
        if ($drive.DriveType -eq 'Removable' -and $drive.IsReady) { $letters[$drive.Name]=$true }
    }
    $storage='root/Microsoft/Windows/Storage'
    $external=@(Get-CimInstance -Namespace $storage -ClassName MSFT_Disk -Filter 'BusType=7 OR BusType=12 OR BusType=13' -OperationTimeoutSec 2 -ErrorAction SilentlyContinue |
        Where-Object { !$_.IsBoot -and !$_.IsSystem } | ForEach-Object Number)
    if ($external.Count) {
        foreach ($p in Get-CimInstance -Namespace $storage -ClassName MSFT_Partition -OperationTimeoutSec 2 -ErrorAction SilentlyContinue) {
            if ($p.DiskNumber -in $external -and [int]$p.DriveLetter -ne 0) {
                $letters["$($p.DriveLetter):\"]=$true
            }
        }
    }
    $letters.Keys | Sort-Object
}

$appsCache = Join-Path $yasb 'ShortcutIcons\Resources'
$cacheEntries = @{}
$indexFile = Get-PlainFile (Join-Path $appsCache 'index.json')
if ($indexFile -and $indexFile.Length -le 262144) {
    try {
        foreach($entry in @([IO.File]::ReadAllText($indexFile.FullName,[Text.Encoding]::UTF8) | ConvertFrom-Json -ErrorAction Stop)) {
            if ($entry.link -is [string] -and $entry.stamp -is [string]) {$cacheEntries[$entry.link] = $entry}
        }
    } catch {}
}

# Separate capped cache: no pruning of the Apps cache or arbitrary deletions.
$privateCache = Join-Path $yasb 'PaletteIcons'
$cacheRoom = 0
$extractCount = 0
$iconStopwatch = [Diagnostics.Stopwatch]::new()
if (!$ReadOnly -and (Test-PlainDirectory (Get-FullLocal $yasb)) -and !(Test-Path -LiteralPath $privateCache)) {
    try { [void][IO.Directory]::CreateDirectory($privateCache) } catch {}
}
if (Test-PlainDirectory (Get-FullLocal $privateCache)) {
    try {
        $cacheCount=0
        foreach ($cached in [IO.Directory]::EnumerateFiles($privateCache,'*.png')) {
            if (++$cacheCount -ge 320) { break }
        }
        $cacheRoom = [Math]::Max(0,320-$cacheCount)
    } catch {}
}

function Get-RowIcon($File, $Meta, $Target, [string]$Volume) {
    $old = $cacheEntries[$File.FullName]
    if ($old -and $old.stamp -eq "$Volume|$($File.LastWriteTimeUtc.Ticks)|$($File.Length)") {
        $cachedSource = Get-PlainFile ([string]$old.path)
        $ri = 0
        if ($cachedSource -and [int]::TryParse([string]$old.index,[ref]$ri)) {
            $stamp="$Volume|$($old.path)|$ri|$($cachedSource.LastWriteTimeUtc.Ticks)|$($cachedSource.Length)"
            $image=Get-PlainFile (Join-Path $appsCache ((Get-Digest $stamp)+'.png'))
            if ($image -and $image.Length -le 262144) { return ([uri]$image.FullName).AbsoluteUri }
        }
    }
    $resource = $null
    $iconIndex = 0
    if ($Meta -and $Meta.Icon) {
        $resource = Get-PlainFile ([Environment]::ExpandEnvironmentVariables($Meta.Icon.Trim('"')))
        $iconIndex = $Meta.IconIndex
    }
    if ($null -eq $resource -or $resource.Extension -notin '.dll','.ico','.exe' -or [Math]::Abs([long]$iconIndex) -gt 65535) {
        $resource = $Target; $iconIndex = 0
    }
    if (!$resource -or !$reader -or !(Test-PlainDirectory (Get-FullLocal $privateCache))) { return '' }
    $digest = Get-Digest ("$($resource.FullName.ToLowerInvariant())|$iconIndex|$($resource.LastWriteTimeUtc.Ticks)|$($resource.Length)")
    $png = Join-Path $privateCache "$digest.png"
    $image = Get-PlainFile $png
    if ($image -and $image.Length -le 65536) { return ([uri]$image.FullName).AbsoluteUri }
    if ($ReadOnly -or $script:cacheRoom -le 0 -or $script:extractCount -ge 12 -or $iconStopwatch.ElapsedMilliseconds -ge 950) { return '' }
    if ([IO.DriveInfo]::new($resource.FullName.Substring(0,3)).DriveType -ne 'Fixed') { return '' }
    ++$script:extractCount
    try {
        $iconStopwatch.Start()
        $bytes = [PaletteLinkMetadata]::IconPng($resource.FullName,$iconIndex)
        if (!$bytes -or $bytes.Length -gt 65536) { return '' }
        $stream = [IO.FileStream]::new($png,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($bytes,0,$bytes.Length) } finally {$stream.Dispose()}
        --$script:cacheRoom
        return ([uri]$png).AbsoluteUri
    } catch { return '' } finally { $iconStopwatch.Stop() }
}

function Add-Folder([string]$Title,[string]$Path) {
    $path=Get-FullLocal $Path
    if (!$path -or !(Test-PlainDirectory $path) -or !$seen.Add($path)) {return}
    $rows.Add(@{title=$Title;detail=$path;url=([uri]$path).AbsoluteUri;kind='folder';
        id=('Folders:'+(Get-Digest $path.ToLowerInvariant()));group='Folders';exe='';aliases=@();icon='';targetId=''})
}

function Add-Link([string]$Path,[string]$Group,[string]$Detail,[string]$Volume) {
    $file=Get-PlainFile $Path
    if (!$file -or $file.Extension -ne '.lnk' -or $file.Length -lt 76 -or $file.Length -gt 1048576 -or !$seen.Add($file.FullName)) {return}
    $info=if ($reader) {[PaletteLinkMetadata]::Read($file.FullName)} else {$null}
    if ($reader -and !$info) {return}
    $target=$null
    if ($info) {
        $base=[Environment]::ExpandEnvironmentVariables($info.BasePath.Trim('"'))
        if ($base) {$target=Get-PlainFile $base}
        if (!$target -and $info.Relative -and !$base -and $info.Relative -notmatch '^[\\/:]' -and $info.Relative.IndexOf(':') -lt 0) {
            try {$target=Get-PlainFile ([IO.Path]::Combine($file.DirectoryName,$info.Relative))} catch {}
        }
        if ($target -and $target.Extension -ne '.exe') {$target=$null}
    }
    $exe=if ($target) {$target.Name}else{''}
    $targetId=if ($target) {$target.FullName.ToLowerInvariant()}else{''}
    $aliases=if ($target) {@($target.Name,[IO.Path]::GetFileNameWithoutExtension($target.Name))}else{@()}
    $restricted=[bool]($info -and ($info.NetworkTarget -or $info.RunAsOtherUser))
    $icon=if($restricted){''}else{Get-RowIcon $file $info $target $Volume}
    $variant=if($info -and $info.HasArguments){Get-Digest $file.FullName.ToLowerInvariant()}else{''}
    if ($restricted) { $Detail += ' · нужен запуск из Проводника' }
    $rows.Add(@{title=[IO.Path]::GetFileNameWithoutExtension($file.Name);detail=$Detail;url=([uri]$file.FullName).AbsoluteUri;kind='shortcut';
        id=($Group+':'+(Get-Digest $file.FullName.ToLowerInvariant()));group=$Group;exe=$exe;aliases=@($aliases);icon=$icon;targetId=$targetId;variant=$variant;restricted=$restricted;recentEligible=[bool]($target -and $info -and !$info.HasArguments -and !$restricted)})
}

function Add-LinkDirectory([string]$Path,[string]$Group,[string]$Detail,[string]$Volume,[int]$Limit,[int]$Depth) {
    $path=Get-FullLocal $Path
    if (!$path -or !(Test-PlainDirectory $path)) {return}
    $todo=[Collections.Generic.Queue[object]]::new()
    $todo.Enqueue(@{path=$path;depth=0})
    $visited=0
    $scanned=0
    while ($todo.Count -gt 0 -and $visited -lt 160 -and $scanned -lt $Limit) {
        $directory=$todo.Dequeue()
        $visited++
        try {
            foreach ($link in [IO.Directory]::EnumerateFiles($directory.path,'*.lnk')) {
                Add-Link $link $Group $Detail $Volume
                if (++$scanned -ge $Limit) {break}
            }
            if ($directory.depth -ge $Depth) {continue}
            foreach ($child in [IO.Directory]::EnumerateDirectories($directory.path)) {
                if ($todo.Count -ge 160) {break}
                if (Test-PlainDirectory $child) {$todo.Enqueue(@{path=$child;depth=($directory.depth+1)})}
            }
        } catch {}
    }
}

Add-Folder 'Домашняя папка' $env:USERPROFILE
foreach ($entry in @(@('Рабочий стол','Desktop'),@('Документы','MyDocuments'),@('Изображения','MyPictures'),@('Музыка','MyMusic'),@('Видео','MyVideos'))) {
    Add-Folder $entry[0] ([Environment]::GetFolderPath($entry[1]))
}
Add-Folder 'Загрузки' (Join-Path $env:USERPROFILE 'Downloads')
foreach ($drive in [IO.DriveInfo]::GetDrives()) {
    if ($drive.DriveType -in 'Fixed','Removable' -and $drive.IsReady) { Add-Folder ("Диск " + $drive.Name) $drive.RootDirectory.FullName }
}
Add-LinkDirectory (Join-Path $yasb 'ShortcutLibrary') AppsLocal 'Ярлыки виджета «Приложения»' local 400 0
foreach ($root in @(Get-PortableRoots)) {
    $letter=$root.Substring(0,2)
    $disk=Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$letter'" -OperationTimeoutSec 2 -ErrorAction SilentlyContinue | Select-Object -First 1
    $volume=if($disk.VolumeSerialNumber){$disk.VolumeSerialNumber}else{$letter}
    $label=if($disk.VolumeName){$disk.VolumeName+" ($letter)"}else{"Накопитель ($letter)"}
    Add-LinkDirectory $root AppsExternal $label $volume 150 0
}
foreach ($folder in 'StartMenu','CommonStartMenu') {
    Add-LinkDirectory ([Environment]::GetFolderPath($folder)) StartMenu 'Меню «Пуск»' local 270 6
}
$recent = @{}
$recentFile=Get-PlainFile (Join-Path $PSScriptRoot 'PaletteRecents.ps1')
if ($recentFile) {
    try {
        . $recentFile.FullName
        $recent = Get-PaletteRecentRanks -Rows @($rows.ToArray())
    } catch { $recent = @{} }
}
foreach ($row in $rows) {
    if ($recent -is [hashtable] -and $recent.ContainsKey($row.id)) { $row.recentRank=[int]$recent[$row.id] }
    $row.Remove('recentEligible')
}
ConvertTo-Json -Compress -Depth 5 -InputObject @($rows.ToArray() | Sort-Object group,title,id)
$sha.Dispose()