Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$storage = 'root/Microsoft/Windows/Storage'

$mediaTypes = @{ 0 = 'Unspecified'; 3 = 'HDD'; 4 = 'SSD'; 5 = 'SCM' }
$busTypes = @{
    0 = 'Unknown'; 1 = 'SCSI'; 2 = 'ATAPI'; 3 = 'ATA'; 4 = '1394'; 5 = 'SSA'; 6 = 'Fibre Channel'; 7 = 'USB'; 8 = 'RAID'
    9 = 'iSCSI'; 10 = 'SAS'; 11 = 'SATA'; 12 = 'SD'; 13 = 'MMC'; 15 = 'File Backed Virtual'; 16 = 'Storage Spaces'
    17 = 'NVMe'; 18 = 'SCM'; 19 = 'UFS'
}
$healthStates = @{ 0 = 'Healthy'; 1 = 'Warning'; 2 = 'Unhealthy'; 5 = 'Unknown' }

function Get-EnumName([hashtable] $Table, $Value, [string] $Fallback) {
    if ($null -ne $Value -and $Table.ContainsKey([int]$Value)) { $Table[[int]$Value] } else { $Fallback }
}

$disks = @(Get-CimInstance -Namespace $storage -ClassName MSFT_PhysicalDisk | ForEach-Object {
        $number = 0
        if (-not [int]::TryParse("$($_.DeviceId)", [ref] $number)) { return }
        [pscustomobject]@{
            number    = $number
            model     = "$($_.FriendlyName)".Trim()
            mediaType = Get-EnumName $mediaTypes $_.MediaType 'Unspecified'
            busType   = Get-EnumName $busTypes $_.BusType 'Unknown'
            health    = Get-EnumName $healthStates $_.HealthStatus 'Unknown'
            size      = [int64]$_.Size
        }
    })

$keys=@{}
foreach ($drive in (Get-CimInstance Win32_DiskDrive -ErrorAction SilentlyContinue)) {
    $keys[[int]$drive.Index]=$drive.SerialNumber
    if (-not $drive.Size) { continue }
    $disk = $disks | Where-Object number -eq $drive.Index | Select-Object -First 1
    if (-not $disk) {
        $disks += [pscustomobject]@{
            number = [int]$drive.Index
            model = "$($drive.Model)"
            mediaType = 'Unspecified'
            busType = "$($drive.InterfaceType)"
            health = 'Unknown'
            size = [int64]$drive.Size
        }
    } elseif ($drive.Model -match 'SD(XC|HC)? card' -and $disk.model -ne $drive.Model) {
        $disk.model = "$($drive.Model) ($($disk.model))"
    }
}

$diskOfLetter = @{}
Get-CimInstance -Namespace $storage -ClassName MSFT_Partition |
    Where-Object { [int]$_.DriveLetter -ne 0 } |
    ForEach-Object { $diskOfLetter["$($_.DriveLetter)"] = [int]$_.DiskNumber }

$portableNumbers = @($disks | Where-Object { $_.model -match "SD(XC|HC)? card" -or $_.busType -in "SD","USB","MMC" } | ForEach-Object number)
$portableLetters = @($diskOfLetter.Keys | Where-Object { $diskOfLetter[$_] -in $portableNumbers })
$volumes = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType = 3 OR DriveType = 2' | ForEach-Object {
        $letter = "$($_.DeviceID)".TrimEnd(':')
        if (-not $_.Size -or $null -eq $_.FreeSpace) { return }
        if (-not $diskOfLetter.ContainsKey($letter)) {
            $part = Get-CimAssociatedInstance -InputObject $_ -ResultClassName Win32_DiskPartition -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($part) { $diskOfLetter[$letter] = [int]$part.DiskIndex }
        }
        if ($_.DriveType -eq 2 -and (!$diskOfLetter.ContainsKey($letter) -or $diskOfLetter[$letter] -notin @($disks | ForEach-Object number))) {
            $number = -[int][char]$letter
            $diskOfLetter[$letter] = $number
            $disks += [pscustomobject]@{
                number=$number; model="Removable drive ($letter)"; mediaType='Unspecified'
                busType='Removable'; health='Unknown'; size=[int64]$_.Size
            }
        }
        if ($diskOfLetter.ContainsKey($letter) -and @($disks | ForEach-Object { $_.number }) -contains $diskOfLetter[$letter]) {
            [pscustomobject]@{
                removable = ($_.DriveType -eq 2 -or $letter -in $portableLetters)
                letter = $letter
                label  = "$($_.VolumeName)"
                size   = [int64]$_.Size
                free   = [int64]$_.FreeSpace
                disk   = $diskOfLetter[$letter]
            }
        }
    })

$path=Join-Path $env:LOCALAPPDATA "YASB\DiskActivity.json"
try {
    $history=@()
    if(Test-Path -LiteralPath $path){$history=@((Get-Content -Raw -Encoding UTF8 -LiteralPath $path|ConvertFrom-Json))}
    $rates=@(Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -ErrorAction SilentlyContinue)
    $now=Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $seen=@()
    foreach($disk in $disks) {
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $id=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes("$($disk.model)|$($disk.size)|$($keys[$disk.number])")))
        } finally { $sha.Dispose() }
        $seen+=$id
        $stat=$history|Where-Object id -eq $id|Select-Object -First 1
        if(!$stat){
            $stat=[pscustomobject]@{id=$id;online=$false;log=@();n=0;r=0.0;w=0.0;peakR=0.0;peakW=0.0}
            $history+=$stat
        }
        if(!$stat.online){$stat.log=@(@("$now  Connected")+$stat.log|Select-Object -First 6);$stat.online=$true}
        $rate=$rates|Where-Object {($_.Name -split ' ')[0] -eq "$($disk.number)"}|Select-Object -First 1
        if($rate){
            $r=$rate.DiskReadBytesPersec/1MB
            $v=$rate.DiskWriteBytesPersec/1MB
            $stat.n++
            $stat.r+=$r
            $stat.w+=$v
            $stat.peakR=[math]::Max([double]$stat.peakR,$r)
            $stat.peakW=[math]::Max([double]$stat.peakW,$v)
        }
        $n=[math]::Max(1,[int]$stat.n)
        $lines=@("Read / write in MiB/s  /  $($stat.n) samples",("Peak      {0:F2} / {1:F2}" -f $stat.peakR,$stat.peakW),("Average   {0:F2} / {1:F2}" -f ($stat.r/$n),($stat.w/$n)))+$stat.log
        $disk|Add-Member -NotePropertyName activity -NotePropertyValue ($lines -join [Environment]::NewLine)
    }
    foreach($stat in $history){
        if($stat.online -and $stat.id -notin $seen){$stat.online=$false;$stat.log=@(@("$now  Disconnected")+$stat.log|Select-Object -First 6)}
    }
    $tmp=$path+'.tmp'
    [IO.File]::WriteAllText($tmp,(ConvertTo-Json -InputObject $history -Compress -Depth 5))
    if([IO.File]::Exists($path)){[IO.File]::Replace($tmp,$path,$path+".previous")}else{[IO.File]::Move($tmp,$path)}
} catch { [Console]::Error.WriteLine($_.Exception.Message) }

[pscustomobject]@{ disks = $disks; volumes = $volumes } | ConvertTo-Json -Depth 4 -Compress
