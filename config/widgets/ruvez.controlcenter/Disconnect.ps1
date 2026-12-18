param([string]$Address, [switch]$Check)
$ErrorActionPreference='Stop'
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class RadioLink {
    [DllImport("bthprops.cpl",SetLastError=true)]
    static extern IntPtr BluetoothFindFirstRadio(ref int size, out SafeFileHandle radio);
    [DllImport("bthprops.cpl",SetLastError=true)]
    static extern bool BluetoothFindNextRadio(IntPtr find, out SafeFileHandle radio);
    [DllImport("bthprops.cpl")] static extern bool BluetoothFindRadioClose(IntPtr find);
    [DllImport("kernel32.dll",SetLastError=true)]
    static extern bool DeviceIoControl(SafeFileHandle h, uint code, ref ulong input, int size, IntPtr output, int length, out uint received, IntPtr asyncPtr);
    public static bool Run(ulong address, bool check) {
        int size=4;
        SafeFileHandle radio;
        IntPtr find=BluetoothFindFirstRadio(ref size,out radio);
        if (find==IntPtr.Zero) return false;
        try {
            do {
                using (radio) {
                    if(check) return true;
                    uint count;
                    if(DeviceIoControl(radio,0x41000C,ref address,8,IntPtr.Zero,0,out count,IntPtr.Zero)) return true;
                }
            } while(BluetoothFindNextRadio(find,out radio));
            return false;
        } finally { BluetoothFindRadioClose(find); }
    }
}
"@
if ($Check) { [RadioLink]::Run(0,$true); exit }
$hex=$Address -replace '[:-]',''
if ($hex -notmatch '^[a-fA-F0-9]{12}$' -or $hex -eq '000000000000') { exit 2 }
if (![RadioLink]::Run([Convert]::ToUInt64($hex,16),$false)) { exit 1 }
