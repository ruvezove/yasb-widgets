$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
function Get-Properties($device) {
    $table=@{}
    foreach($item in (Invoke-CimMethod -InputObject $device -MethodName GetDeviceProperties -ErrorAction SilentlyContinue).deviceProperties) {
        if($item.KeyName) { $table[$item.KeyName]=$item.Data }
    }
    return $table
}
function Read-BatteryReports {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null=[Windows.Devices.Power.Battery,Windows.Devices.Power,ContentType=WindowsRuntime]
    $null=[Windows.Devices.Enumeration.DeviceInformation,Windows.Devices.Enumeration,ContentType=WindowsRuntime]
    $null=[Windows.Devices.Enumeration.DeviceInformationCollection,Windows.Devices.Enumeration,ContentType=WindowsRuntime]
    $asTask=[System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 -and $_.GetGenericArguments().Count -eq 1 } | Select-Object -First 1
    $query=[Windows.Devices.Enumeration.DeviceInformation]::FindAllAsync([Windows.Devices.Power.Battery]::GetDeviceSelector(),[string[]]@('System.Devices.ContainerId'))
    $task=$asTask.MakeGenericMethod([Windows.Devices.Enumeration.DeviceInformationCollection]).Invoke($null,@($query))
    foreach ($info in $task.GetAwaiter().GetResult()) {
        $id=[string]$info.Properties['System.Devices.ContainerId']
        if (!$id -or !$mice.ContainsKey($id)) { continue }
        $request=[Windows.Devices.Power.Battery]::FromIdAsync($info.Id)
        $battery=$asTask.MakeGenericMethod([Windows.Devices.Power.Battery]).Invoke($null,@($request)).GetAwaiter().GetResult()
        if (!$battery) { continue }
        $report=$battery.GetReport()
        if ($null -ne $report.RemainingCapacityInMilliwattHours -and $report.FullChargeCapacityInMilliwattHours -gt 0) {
            $mice[$id].level=[Math]::Min(100,[Math]::Round(100*$report.RemainingCapacityInMilliwattHours/$report.FullChargeCapacityInMilliwattHours))
            $mice[$id].charging=($report.Status.ToString() -eq 'Charging')
        }
    }
}
$mice=@{}
$hardware=Get-CimInstance Win32_PnPEntity -Filter "Present=True AND (DeviceID LIKE 'HID%VID_%' OR DeviceID LIKE 'USB%VID_%')"
$ids=@()
foreach ($mouse in $hardware | Where-Object PNPClass -eq 'Mouse') {
    if ($mouse.DeviceID -notmatch '^HID\\(VID_[\dA-F]{4}&PID_[\dA-F]{4})') { continue }
    $key=$Matches[1]
    if (!($hardware | Where-Object { $_.DeviceID.StartsWith("USB\$key") })) {continue}
    $props=Get-Properties $mouse
    $container=([string]$props.DEVPKEY_Device_ContainerId).Trim('{}')
    if (!$container -or $container -eq '00000000-0000-0000-ffff-ffffffffffff') { continue }
    $ids+=$key
    $mice[$container]=[pscustomobject]@{name='USB mouse';receiver=($key -eq 'VID_056D&PID_00B9');level=-1;charging=$false}
}
foreach ($node in $hardware) {
    if ($node.DeviceID -notmatch '^(USB|HID)\\(VID_[\dA-F]{4}&PID_[\dA-F]{4})' -or $Matches[2] -notin $ids) { continue }
    $props=Get-Properties $node
    $container=([string]$props.DEVPKEY_Device_ContainerId).Trim('{}')
    if (!$mice.ContainsKey($container)) { continue }
    if ($node.DeviceID -like 'HID\VID_056D&PID_00B9&MI_02\*') {
        try {
            if (!('VitumiReader' -as [type])) { Add-Type -Path (Join-Path $PSScriptRoot 'VitumiReader.cs') }
            $packet=[VitumiReader]::Status($node.DeviceID)
            $reading=[VitumiReader]::Decode($packet)
            if ($reading) {
                $mice[$container].level=$reading[0]
                $mice[$container].charging=($reading[1] -eq 1)
            }
        } catch { [Console]::Error.WriteLine($_.Exception.Message) }
    }
    $desc=$props.DEVPKEY_Device_BusReportedDeviceDesc
    if ($desc -and $node.DeviceID -match '^USB\\[^\\]+\\' -and $node.DeviceID -notmatch '&MI_') { $mice[$container].name=$desc }
    foreach($key in $props.Keys) {
        if ($key -match 'Battery(Level|Percentage)$|104EA319-6EE2-4701-BD47-8DDBF425BBE5\}\s*2$' -and [string]$props[$key] -match '^(\d{1,2}|100)$') {
            $mice[$container].level=[int]$props[$key]
        }
    }
}
if ($mice.Count) { try { Read-BatteryReports } catch { [Console]::Error.WriteLine($_.Exception.Message) } }
@{devices=@($mice.Values | Where-Object { $_.level -ge 0 -or $_.name -notmatch 'N-KEY Device|keyboard|touchpad' } | Sort-Object name)} | ConvertTo-Json -Compress -Depth 4
