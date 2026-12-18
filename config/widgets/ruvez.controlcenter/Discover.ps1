$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$meta="$env:SystemRoot\System32\WinMetadata"
$refs=@('System.Runtime.WindowsRuntime.dll','System.Runtime.InteropServices.WindowsRuntime.dll',"$meta\Windows.Devices.winmd","$meta\Windows.Foundation.winmd","$meta\Windows.Storage.winmd","$meta\Windows.System.winmd")
$source=@"
using System;
using System.Collections.Generic;
using Windows.Devices.Enumeration;
using Windows.Devices.Bluetooth;
public static class Discovery {
    public static string[] Scan(int ms) {
        var found = new Dictionary<string,DeviceInformation>();
        var watchers = new List<DeviceWatcher>();
        try {
            foreach (string selector in new [] {BluetoothDevice.GetDeviceSelectorFromPairingState(false),
                                                BluetoothLEDevice.GetDeviceSelectorFromPairingState(false)}) {
                var watcher = DeviceInformation.CreateWatcher(selector, new [] {"System.Devices.Aep.IsPresent"}, DeviceInformationKind.AssociationEndpoint);
                watcher.Added += (sender, info) => { lock(found) found[info.Id] = info; };
                watcher.Updated += (sender, change) => {
                    lock(found) {
                        DeviceInformation info;
                        if (found.TryGetValue(change.Id, out info)) info.Update(change);
                    }
                };
                watcher.Removed += (sender, change) => { lock(found) found.Remove(change.Id); };
                watcher.Start();
                watchers.Add(watcher);
            }
            System.Threading.Thread.Sleep(ms);
            var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            lock(found) {
                foreach (var device in found.Values) {
                    object present;
                    if (device.Properties.TryGetValue("System.Devices.Aep.IsPresent",out present) && false.Equals(present)) continue;
                    if (!String.IsNullOrWhiteSpace(device.Name)) names.Add(device.Name.Trim());
                }
            }
            return new List<string>(names).ToArray();
        } finally {
            foreach(var watcher in watchers)
                if(watcher.Status == DeviceWatcherStatus.Started || watcher.Status == DeviceWatcherStatus.EnumerationCompleted) watcher.Stop();
        }
    }
}
"@
$options=New-Object System.CodeDom.Compiler.CompilerParameters
$options.GenerateInMemory=$true
$options.ReferencedAssemblies.AddRange([string[]]($refs+@('System.dll','System.Core.dll','System.Runtime.dll','System.Collections.dll')))
$result=(New-Object Microsoft.CSharp.CSharpCodeProvider).CompileAssemblyFromSource($options,$source)
if ($result.Errors.HasErrors) {throw ($result.Errors -join ' ')}
$type=$result.CompiledAssembly.GetType('Discovery')
@{names=@($type::Scan(10000))} | ConvertTo-Json -Compress
