param([ValidateSet('Read','On','Off')][string]$Action='Read')
$ErrorActionPreference='Stop'
if ($Action -eq 'Read') {
    $state=(Get-Item 'HKLM:\SYSTEM\CurrentControlSet\Control\RadioManagement\SystemRadioState').GetValue('')
    if ($null -ne $state) { [int]($state -eq 1); exit }
}

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class FlightMode {
    [ComImport, Guid("DB3AFBFB-08E6-46C6-AA70-BF9A34C30AB7"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IRadioManager {
        void Supported(out int state);
        void Instances(out IntPtr collection);
        void State(out int enabled,out int slider,out int reason);
        void SetState(int enabled);
    }
    public static int Run(string action) {
        var cls=Type.GetTypeFromCLSID(new Guid("581333F6-28DB-41BE-BC7A-FF201F12F3F6"));
        var manager=(IRadioManager)Activator.CreateInstance(cls);
        try {
            int enabled, slider, reason;
            manager.State(out enabled,out slider,out reason);
            if (action!="Read") {
                int desired=action=="On"?0:1;
                if (enabled!=desired) manager.SetState(desired);
                manager.State(out enabled,out slider,out reason);
            }
            return enabled==0 ? 1 : 0;
        } finally { Marshal.ReleaseComObject(manager); }
    }
}
"@
[FlightMode]::Run($Action)
