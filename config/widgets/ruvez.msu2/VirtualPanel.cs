using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Text;
using System.Runtime.InteropServices;
using System.Diagnostics;
using System.IO;
using System.Threading;

class VirtualPanel {
    const string HardwareId = @"Root\MttVDD";
    const string DevicePrefix = @"ROOT\DISPLAY\";
    const string MutexName = "Local\\YasbPortableVDD";
    const int HardwareIds = 1;
    const int RemoveDevice = 5;
    const int NoMoreItems = 259;
    const uint MultiString = 7;
    static readonly Guid DisplayClass = new Guid("4d36e968-e325-11ce-bfc1-08002be10318");

    [StructLayout(LayoutKind.Sequential)]
    struct Device {public int size;public Guid kind;public uint node;public IntPtr reserved;}
    [DllImport("setupapi.dll",SetLastError=true)]static extern IntPtr SetupDiCreateDeviceInfoList(ref Guid kind,IntPtr owner);
    [DllImport("setupapi.dll",SetLastError=true,CharSet=CharSet.Unicode)]static extern bool SetupDiCreateDeviceInfoW(IntPtr set,string name,ref Guid kind,string description,IntPtr owner,int flags,ref Device device);
    [DllImport("setupapi.dll",SetLastError=true,CharSet=CharSet.Unicode)]static extern bool SetupDiSetDeviceRegistryPropertyW(IntPtr set,ref Device device,int field,byte[] bytes,int length);
    [DllImport("setupapi.dll",SetLastError=true)]static extern bool SetupDiCallClassInstaller(int operation,IntPtr set,ref Device device);
    [DllImport("setupapi.dll")]static extern bool SetupDiDestroyDeviceInfoList(IntPtr set);
    [DllImport("setupapi.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr SetupDiGetClassDevsW(ref Guid kind, string enumerator, IntPtr owner, uint flags);
    [DllImport("setupapi.dll", SetLastError = true)]
    static extern bool SetupDiEnumDeviceInfo(IntPtr set, uint index, ref Device device);
    [DllImport("setupapi.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool SetupDiGetDeviceInstanceIdW(IntPtr set, ref Device device, StringBuilder instance, int capacity, out int required);
    [DllImport("setupapi.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool SetupDiGetDeviceRegistryPropertyW(IntPtr set, ref Device device, int field, out uint type, [Out] byte[] buffer, int size, out int required);
    [DllImport("newdev.dll",SetLastError=true,CharSet=CharSet.Unicode)]static extern bool UpdateDriverForPlugAndPlayDevicesW(IntPtr window,string hardware,string inf,int flags,out bool restart);

    static bool IsVirtualPanel(IntPtr set, ref Device device) {
        int required;
        var instance = new StringBuilder(200);
        if (!SetupDiGetDeviceInstanceIdW(set, ref device, instance, instance.Capacity, out required) ||
            !instance.ToString().StartsWith(DevicePrefix, StringComparison.OrdinalIgnoreCase))
            return false;

        uint kind;
        SetupDiGetDeviceRegistryPropertyW(set, ref device, HardwareIds, out kind, null, 0, out required);
        if (required <= 0) return false;
        var property = new byte[required];
        if (!SetupDiGetDeviceRegistryPropertyW(set, ref device, HardwareIds, out kind, property, property.Length, out required) || kind != MultiString)
            return false;
        foreach (string id in Encoding.Unicode.GetString(property, 0, required).Split('\0')) {
            if (String.Equals(id, HardwareId, StringComparison.OrdinalIgnoreCase)) return true;
        }
        return false;
    }

    static bool FindVirtualPanels(bool remove) {
        Guid kind = DisplayClass;
        IntPtr set = SetupDiGetClassDevsW(ref kind, null, IntPtr.Zero, 0);
        if (set == new IntPtr(-1)) throw new Win32Exception();
        try {
            var targets = new List<Device>();
            for (uint index = 0; ; index++) {
                var device = new Device { size = Marshal.SizeOf(typeof(Device)) };
                if (!SetupDiEnumDeviceInfo(set, index, ref device)) {
                    int error = Marshal.GetLastWin32Error();
                    if (error != NoMoreItems) throw new Win32Exception(error);
                    break;
                }
                if (IsVirtualPanel(set, ref device)) {
                    if (!remove) return true;
                    targets.Add(device);
                }
            }
            foreach (var target in targets) {
                var device = target;
                if (!SetupDiCallClassInstaller(RemoveDevice, set, ref device)) throw new Win32Exception();
            }
            return targets.Count > 0;
        } finally {
            SetupDiDestroyDeviceInfoList(set);
        }
    }

    static int WithGuard(Func<int> action, int wait, int whenBusy) {
        using (var guard = new Mutex(false, MutexName)) {
            try {
                if (!guard.WaitOne(wait)) return whenBusy;
            } catch (AbandonedMutexException) { }
            try { return action(); }
            finally { guard.ReleaseMutex(); }
        }
    }

    static int RequestRemoval() {
        if (!FindVirtualPanels(false)) return 0;
        var start = new ProcessStartInfo(typeof(VirtualPanel).Assembly.Location, "remove-elevated") {
            UseShellExecute = true,
            Verb = "runas",
            WindowStyle = ProcessWindowStyle.Hidden
        };
        using (var elevated = Process.Start(start)) {
            elevated.WaitForExit();
            return elevated.ExitCode;
        }
    }
    static bool Wanted(){
        string path=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"YASB","MSU2.ini");
        bool display=false,stream=true;
        foreach(string line in File.ReadAllLines(path)){
            if(line.Trim()=="mode=Display")display=true;
            if(line.Trim()=="streaming=false")stream=false;
        }
        return display&&stream;
    }
    static void WaitForMode(){
        var gap=Stopwatch.StartNew();
        int inactive=0;
        int session;
        using(var owner=Process.GetCurrentProcess())session=owner.SessionId;
        string screen=Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"Screen.exe");
        while(gap.Elapsed.TotalSeconds<35){
            Thread.Sleep(1000);
            try{
                if(!Wanted()){if(++inactive>=3)return;}
                else inactive=0;
                foreach(var p in Process.GetProcessesByName("Screen")){
                    using(p) try{
                        if(p.SessionId==session&&String.Equals(p.MainModule.FileName,screen,StringComparison.OrdinalIgnoreCase))gap.Restart();
                    }catch(InvalidOperationException){}catch(System.ComponentModel.Win32Exception){}
                }
            }catch(IOException){}catch(InvalidOperationException){}catch(System.ComponentModel.Win32Exception){}
        }
    }
    static int Main(string[] args) {
        if (args.Length != 1) return 87;
        try {
            switch (args[0]) {
                case "status":
                    Console.WriteLine(FindVirtualPanels(false) ? "present" : "missing");
                    return 0;
                case "remove":
                    return RequestRemoval();
                case "remove-elevated":
                    return WithGuard(delegate { FindVirtualPanels(true); return 0; }, 5000, 170);
                default:
                    return WithGuard(delegate { return Install(args); }, 0, 0);
            }
        } catch (Win32Exception error) {
            return error.NativeErrorCode;
        } catch (Exception error) {
            return error.HResult;
        }
    }
    static int Install(string[] args){
        int pid;
        if(args.Length!=1||!int.TryParse(args[0],out pid))return 1;
        try{
            using(var owner=Process.GetProcessById(pid)){
                if(owner.ProcessName!="Screen"&&owner.ProcessName!="yasb")return 1;
                string store=Path.Combine(Environment.SystemDirectory,"DriverStore","FileRepository");
                var files=Directory.GetDirectories(store,"mttvdd.inf_amd64_*");
                if(files.Length!=1)return 3;
                string inf=Path.Combine(files[0],"mttvdd.inf");
                if(!File.Exists(inf))return 4;
                Guid kind=DisplayClass;
                var dev=new Device{size=Marshal.SizeOf(typeof(Device))};
                IntPtr set=SetupDiCreateDeviceInfoList(ref kind,IntPtr.Zero);
                if(set==new IntPtr(-1))return Marshal.GetLastWin32Error();
                bool created=false;
                try{
                    if(!SetupDiCreateDeviceInfoW(set,"Display",ref kind,"MSU2 Virtual Display",IntPtr.Zero,1,ref dev))return Marshal.GetLastWin32Error();
                    byte[] id=Encoding.Unicode.GetBytes(HardwareId+"\0\0");
                    if(!SetupDiSetDeviceRegistryPropertyW(set,ref dev,HardwareIds,id,id.Length))return Marshal.GetLastWin32Error();
                    if(!SetupDiCallClassInstaller(0x19,set,ref dev))return Marshal.GetLastWin32Error();
                    created=true;
                    bool restart;
                    if(!UpdateDriverForPlugAndPlayDevicesW(IntPtr.Zero,HardwareId,inf,4,out restart)){
                        int err=Marshal.GetLastWin32Error();
                        if(err!=unchecked((int)0xE0000235)&&err!=unchecked((int)0xE0000203))return err;
                    }
                    if(restart)return 3010;
                    WaitForMode();
                    return 0;
                }finally{
                    if(created)SetupDiCallClassInstaller(RemoveDevice,set,ref dev);
                    SetupDiDestroyDeviceInfoList(set);
                }
            }
        }catch(Exception e){return e.HResult;}
    }
}
