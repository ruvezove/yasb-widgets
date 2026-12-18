# Explorer recency for already-catalogued desktop applications.
# No registry enumeration: exact lookups of candidate aliases only.
function ConvertTo-PaletteRot13([string]$Name) {
    $chars = $Name.ToCharArray()
    for ($i = 0; $i -lt $chars.Length; $i++) {
        $n = [int]$chars[$i]
        if ($n -ge 65 -and $n -le 90) { $chars[$i] = [char](65 + (($n - 65 + 13) % 26)) }
        elseif ($n -ge 97 -and $n -le 122) { $chars[$i] = [char](97 + (($n - 97 + 13) % 26)) }
    }
    return (-join $chars)
}

function ConvertTo-PaletteLocalPath([string]$Path, [string]$Extension) {
    if ($Path -notmatch '^[a-zA-Z]:[\\/][^\\/]') { return }
    $tail = $Path.Substring(2)
    if ($tail -match '[:?<>"|*\x00-\x1f]' -or $tail -match '(^|[\\/])\.{1,2}([\\/]|$)' -or $tail -match '[ .]([\\/]|$)') { return }
    try { $full = [IO.Path]::GetFullPath($Path) } catch { return }
    if ([IO.Path]::GetExtension($full) -ne $Extension) { return }
    return $full
}

function Get-PaletteKnownRoots {
    $ids = [ordered]@{
        '905E63B6-C1BF-494E-B29C-65B732D3D21A' = 'ProgramFiles'
        '7C5A40EF-A0FB-4BFC-874A-C0F2E0B9FA8E' = 'ProgramFilesX86'
        '6D809377-6AF0-444B-8957-A3773F02200E' = 'ProgramFiles'
        'F1B32785-6FBA-4FCF-9D55-7B8E7F157091' = 'LocalApplicationData'
        '3EB685DB-65F9-4CF6-A03A-E3EF65729F3D' = 'ApplicationData'
        'B4BFCC3A-DB2C-424C-B029-7FE99A87C641' = 'DesktopDirectory'
        'C4AA340D-F20F-4863-AFEF-F87EF2E6BA25' = 'CommonDesktopDirectory'
        '0139D44E-6AFE-49F2-8690-3DAFCAE6FFB8' = 'CommonPrograms'
        'A77F5D77-2E2B-44C3-A6A2-ABA601054A51' = 'Programs'
        '625B53C3-AB48-4EC1-BA1F-A1EF4146FC19' = 'StartMenu'
        'A4115719-D62E-491D-AA7C-E74B8BE3B067' = 'CommonStartMenu'
        'F38BF404-1D43-42F2-9305-67DE0B28FC23' = 'Windows'
        '1AC14E77-02E7-4E5D-B744-2EB1AE5198B7' = 'System'
    }
    $roots = @{}
    foreach ($id in $ids.Keys) {
        $folder = [Environment]::GetFolderPath([Environment+SpecialFolder]$ids[$id], [Environment+SpecialFolderOption]::DoNotVerify)
        if ($folder -match '^[A-Za-z]:[\\/]' -and $folder.Length -gt 3) { $roots[$id] = $folder.TrimEnd('\','/') }
    }
    return $roots
}

function Get-PaletteAliasNames([string]$Path, $Roots) {
    $Path
    foreach ($id in $Roots.Keys) {
        $root = [string]$Roots[$id]
        if ($Path.StartsWith($root + '\',[StringComparison]::OrdinalIgnoreCase)) {
            '{' + $id + '}' + $Path.Substring($root.Length)
        }
    }
}

function Get-PaletteLaunchStamp($Data,[long]$Latest) {
    # Win7+ UserAssist format, exact size. A positive focus duration reduces
    # false hits from explorer actions that only increment the launch counter.
    if ($Data -isnot [byte[]] -or $Data.Length -ne 72) { return 0L }
    $runs = [BitConverter]::ToInt32($Data,4)
    $focus = [BitConverter]::ToInt32($Data,12)
    $stamp = [BitConverter]::ToInt64($Data,60)
    if ($runs -le 0 -or $focus -le 0 -or $stamp -lt 128752416000000000L -or $stamp -gt $Latest) { return 0L }
    return $stamp
}

function Get-PaletteRankEvidence($Rows, $Roots, [scriptblock]$Read, [scriptblock]$IsLocal, [long]$Latest) {
    $found = @{}
    $pathCache = @{}
    $limit = 0
    foreach ($row in $Rows) {
        if (++$limit -gt 3000) { break }
        $id = [string]$row.id
        if ($row.recentEligible -ne $true -or $row.kind -ne 'shortcut' -or $row.group -notin 'AppsLocal','AppsExternal','StartMenu' -or
            $id -notmatch '^[A-Za-z0-9:_-]{1,160}$') { continue }
        $target = ConvertTo-PaletteLocalPath ([string]$row.targetId) '.exe'
        if (!$target -or !(& $IsLocal $target)) { continue }
        # Exclude shortcut-to-document entries whose app is just the shell handler.
        # Index verifies executable-type targets and excludes such shortcuts before calling this function.
        $pathPairs = @(@{Type='Exe'; Path=$target})
        [Uri]$uri = $null
        if (![Uri]::TryCreate([string]$row.url,[UriKind]::Absolute,[ref]$uri) -or !$uri.IsFile -or $uri.IsUnc -or
            $uri.Query -or $uri.Fragment -or $uri.Host -notin '', 'localhost') { continue }
        $link = ConvertTo-PaletteLocalPath $uri.LocalPath '.lnk'
        if (!$link -or !(& $IsLocal $link)) { continue }
        $pathPairs += @{Type='Link'; Path=$link}
        $best = 0L
        foreach ($p in $pathPairs) {
            $cacheKey = $p.Type + ':' + $p.Path
            if (!$pathCache.ContainsKey($cacheKey)) {
                $newest = 0L
                foreach ($alias in (Get-PaletteAliasNames $p.Path $Roots)) {
                    $data = & $Read $p.Type (ConvertTo-PaletteRot13 $alias)
                    $stamp = Get-PaletteLaunchStamp $data $Latest
                    if ($stamp -gt $newest) { $newest = $stamp }
                }
                $pathCache[$cacheKey] = $newest
            }
            if ($pathCache[$cacheKey] -gt $best) { $best = $pathCache[$cacheKey] }
        }
        if ($best -gt 0 -and (!$found.ContainsKey($id) -or $found[$id] -lt $best)) { $found[$id] = $best }
    }
    $ordered = @($found.GetEnumerator() | Sort-Object @{Expression='Value';Descending=$true}, @{Expression='Key';Descending=$false})
    $ranks = @{}
    for ($rank = 0; $rank -lt $ordered.Count; $rank++) { $ranks[[string]$ordered[$rank].Key] = $rank }
    return $ranks
}

function Get-PaletteRecentRanks {
    param([object[]]$Rows)
    if (!$Rows -or $Rows.Count -eq 0) { return @{} }
    $exe = $null; $link = $null
    try {
        $parent = 'Software\Microsoft\Windows\CurrentVersion\Explorer\UserAssist\'
        $exe = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($parent + '{CEBFF5CD-ACE2-4F4F-9178-9926F41749EA}\Count',$false)
        $link = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($parent + '{F4E57C4B-2036-45F0-A9AB-443BCFE33D9F}\Count',$false)
        if (!$exe -and !$link) { return @{} }
        $volumes = @{}
        $isLocal = {
            param([string]$Path)
            $drive = $Path.Substring(0,2)
            if (!$volumes.ContainsKey($drive)) {
                try {
                    $kind = [IO.DriveInfo]::new($drive).DriveType
                    $volumes[$drive] = $kind -in [IO.DriveType]::Fixed,[IO.DriveType]::Removable
                } catch { $volumes[$drive] = $false }
            }
            return $volumes[$drive]
        }.GetNewClosure()
        $read = {
            param([string]$Type,[string]$Name)
            $key = if ($Type -eq 'Exe') { $exe } else { $link }
            if ($key) {
                try { return ,($key.GetValue($Name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)) }
                catch { return }
            }
        }.GetNewClosure()
        return Get-PaletteRankEvidence $Rows (Get-PaletteKnownRoots) $read $isLocal ([DateTime]::UtcNow.AddMinutes(5).ToFileTimeUtc())
    } catch { return @{} }
    finally {
        if ($exe) { $exe.Dispose() }
        if ($link) { $link.Dispose() }
    }
}

