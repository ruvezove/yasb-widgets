param([ValidateSet('List','Add','Import','Export','Manage')] [string]$Action='List')
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$library=Join-Path $env:LOCALAPPDATA 'YASB\ShortcutLibrary'
[void][IO.Directory]::CreateDirectory($library)

function Test-Shortcut([string]$Path) {
    if ([IO.Path]::GetExtension($Path) -ne '.lnk') { return $false }
    try {
        $stream=[IO.File]::OpenRead($Path)
        try {
            $header=New-Object byte[] 20
            return $stream.Length -ge 76 -and $stream.Read($header,0,20) -eq 20 -and
                [BitConverter]::ToString($header) -eq '4C-00-00-00-01-14-02-00-00-00-00-00-C0-00-00-00-00-00-00-46'
        } finally { $stream.Dispose() }
    } catch { return $false }
}

function Copy-Shortcuts($Paths,$Destination) {
    $added=0
    $skipped=0
    foreach ($path in $Paths) {
        if (!(Test-Shortcut $path)) { $skipped++; continue }
        $target=Join-Path $Destination ([IO.Path]::GetFileName($path))
        try {
            [IO.File]::Copy($path,$target,$false)
            $added++
        } catch { $skipped++ }
    }
    "Скопировано: $added. Пропущено: $skipped."
}

$message=''
if ($Action -eq 'Manage') {
    Invoke-Item -LiteralPath $library
} elseif ($Action -ne 'List') {
    Add-Type -AssemblyName System.Windows.Forms
    [Windows.Forms.Application]::EnableVisualStyles()
    if ($Action -eq 'Add') {
        $dialog=New-Object Windows.Forms.OpenFileDialog
        $dialog.Title='Добавить ярлыки'
        $dialog.Filter='Ярлыки Windows (*.lnk)|*.lnk'
        $dialog.Multiselect=$true
        $dialog.DereferenceLinks=$false
        $dialog.InitialDirectory=[Environment]::GetFolderPath('DesktopDirectory')
        if ($dialog.ShowDialog() -eq 'OK') { $message=Copy-Shortcuts $dialog.FileNames $library }
    } else {
        $dialog=New-Object Windows.Forms.FolderBrowserDialog
        $dialog.Description=if ($Action -eq 'Import') {'Импортировать ярлыки из папки'} else {'Экспортировать ярлыки в папку'}
        if ($dialog.ShowDialog() -eq 'OK') {
            $from=$library
            $to=$dialog.SelectedPath
            if ($Action -eq 'Import') { $from,$to=$to,$from }
            $message=Copy-Shortcuts ([IO.Directory]::GetFiles($from,'*.lnk')) $to
        }
    }
    $dialog.Dispose()
}
$size=Get-ItemPropertyValue -LiteralPath 'HKCU:\Software\Microsoft\Windows\Shell\Bags\1\Desktop' -Name IconSize -ErrorAction SilentlyContinue
if (!$size -or $size -gt 256) { $size=48 }
$cache=Join-Path $env:LOCALAPPDATA 'YASB\ShortcutIcons\Resources'
[void][IO.Directory]::CreateDirectory($cache)
$used=@{}
$indexFile=Join-Path $cache 'index.json'
$previous=@{}
$next=@{}
if ([IO.File]::Exists($indexFile)) {
    try {
        foreach ($entry in (Get-Content -LiteralPath $indexFile -Encoding UTF8 -Raw | ConvertFrom-Json)) {
            $previous[$entry.link]=$entry
        }
    } catch { $previous=@{} }
}
$shell=New-Object -ComObject WScript.Shell
$sha=[Security.Cryptography.SHA256]::Create()
function Get-ShortcutIcon($file) {
    try {
        $stamp="$volumeId|$($file.LastWriteTimeUtc.Ticks)|$($file.Length)"
        $old=$previous[$file.FullName]
        if ($old -and $old.stamp -eq $stamp) {
            $path=$old.path
            $index=$old.index
        } else {
            $link=$shell.CreateShortcut($file.FullName)
            $path=$link.TargetPath
            $index=0
            if ($link.IconLocation -match '^(.+),\s*(-?\d+)$') {
                $path=[Environment]::ExpandEnvironmentVariables($Matches[1].Trim('"'))
                $index=[int]$Matches[2]
            }
        }
        $next[$file.FullName]=[pscustomobject]@{link=$file.FullName;stamp=$stamp;path=$path;index=$index}
        $local=$path -match '^[a-zA-Z]:\\'
        if ($local) { $local=[IO.DriveInfo]::new($path.Substring(0,1)).DriveType -in 'Fixed','Removable' }
        if (!$local -or ![IO.File]::Exists($path)) { $path=$file.FullName; $index=0 }
        $timestamp=[IO.File]::GetLastWriteTimeUtc($path).Ticks
        $identity="$volumeId|$path|$index|$timestamp|$([IO.FileInfo]::new($path).Length)"
        $key=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($identity))).Replace('-','')
        $png=Join-Path $cache ($key+'.png')
        if (![IO.File]::Exists($png)) {
            if (!('ResourceIcon' -as [type])) {
                Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class ResourceIcon {
    [DllImport("user32.dll",EntryPoint="PrivateExtractIconsW",CharSet=CharSet.Unicode)]
    static extern uint Extract(string path,int index,int cx,int cy,out IntPtr icon,out uint resource,uint count,uint flags);
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr icon);
    public static void Save(string path, int index, string link, string output) {
        IntPtr icon = IntPtr.Zero;
        uint resource;
        try {
            if (Extract(path,index,96,96,out icon,out resource,1,0)==1 && icon!=IntPtr.Zero) {
                using (var source = Icon.FromHandle(icon))
                using (var bmp = source.ToBitmap()) bmp.Save(output,ImageFormat.Png);
                return;
            }
            using (var associated=Icon.ExtractAssociatedIcon(link))
            using (var bmp=associated.ToBitmap()) bmp.Save(output,ImageFormat.Png);
        } finally { if (icon!=IntPtr.Zero) DestroyIcon(icon); }
    }
}
"@
            }
            [ResourceIcon]::Save($path,$index,$file.FullName,$png)
        }
        $used[$key]=$true
        return ([uri]$png).AbsoluteUri
    } catch { return '' }
}

$volumeId='local'
$links=@(Get-ChildItem -LiteralPath $library -File -Filter '*.lnk' | Sort-Object Name | ForEach-Object {
    if (Test-Shortcut $_.FullName) {
        [pscustomobject]@{name=$_.BaseName; icon=(Get-ShortcutIcon $_); url=([uri]$_.FullName).AbsoluteUri}
    }
})

function Get-PortableRoots {
    $letters=@{}
    foreach ($drive in [IO.DriveInfo]::GetDrives()) {
        if ($drive.DriveType -eq 'Removable' -and $drive.IsReady) { $letters[$drive.Name]=$true }
    }
    $storage='root/Microsoft/Windows/Storage'
    $external=@(Get-CimInstance -Namespace $storage -ClassName MSFT_Disk -Filter 'BusType=7 OR BusType=12 OR BusType=13' -ErrorAction SilentlyContinue |
        Where-Object { !$_.IsBoot -and !$_.IsSystem } | ForEach-Object Number)
    if ($external.Count) {
        foreach ($p in Get-CimInstance -Namespace $storage -ClassName MSFT_Partition -ErrorAction SilentlyContinue) {
            if ($p.DiskNumber -in $external -and [int]$p.DriveLetter -ne 0) {
                $letters["$($p.DriveLetter):\"]=$true
            }
        }
    }
    $letters.Keys | Sort-Object
}
foreach ($root in Get-PortableRoots) {
    try {
        $drive=$root.Substring(0,2)
        $disk=(Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$drive'" -ErrorAction SilentlyContinue)
        $serial=$disk.VolumeSerialNumber
        $volumeId=if ($serial) { $serial } else { $drive }
        $label=if ($disk.VolumeName) { $disk.VolumeName } else { "Removable drive ($drive)" }
        $files=Get-ChildItem -LiteralPath $root -File -Filter '*.lnk' -ErrorAction Stop | Sort-Object Name
        foreach($file in $files) {
            if (($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -or !(Test-Shortcut $file.FullName)) {continue}
            $links+=[pscustomobject]@{name=$file.BaseName;drive=$drive;driveLabel=$label;volume=$serial;icon=(Get-ShortcutIcon $file);url=([uri]$file.FullName).AbsoluteUri}
        }
    } catch { continue }
}

$json=ConvertTo-Json -InputObject @($next.Values | Sort-Object link) -Compress
if (![IO.File]::Exists($indexFile) -or [IO.File]::ReadAllText($indexFile) -cne $json) {
    [IO.File]::WriteAllText($indexFile,$json)
}
foreach ($png in Get-ChildItem -LiteralPath $cache -Filter '*.png' -File) {
    if ($png.BaseName -match '^[A-F0-9]{64}$' -and !$used[$png.BaseName] -and $png.LastWriteTimeUtc -lt [DateTime]::UtcNow.AddMinutes(-5)) {
        Remove-Item -LiteralPath $png.FullName -ErrorAction SilentlyContinue
    }
}
[pscustomobject]@{links=$links;iconSize=$size;message=$message} | ConvertTo-Json -Depth 4 -Compress
