using System;
using System.Drawing;
using System.IO;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Web.Script.Serialization;
using System.Threading;
using System.Management;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using Forms=System.Windows.Forms;
using SW=System.Diagnostics.Stopwatch;

partial class Screen {
    static readonly string home=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"YASB");
    static string Local(string name,int age){
        try{
            string p=Path.Combine(home,name);
            if((DateTime.UtcNow-File.GetLastWriteTimeUtc(p)).TotalSeconds<age)return File.ReadAllText(p).Trim();
        }catch{}
        return "";
    }
    static string[] sensors={};
    static string Sensor(int i){return i<sensors.Length && sensors[i]!=""?sensors[i]:"--";}
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr window);
    [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr window,IntPtr dc);
    [DllImport("gdi32.dll")] static extern int GetDeviceCaps(IntPtr dc,int index);
    [DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint value);
    [DllImport("winmm.dll")] static extern uint timeEndPeriod(uint value);
    static int hz,mouseHz,packets;
    [StructLayout(LayoutKind.Sequential)]struct Raw {public ushort page,usage;public uint flags;public IntPtr target;}
    [DllImport("user32.dll")]static extern bool RegisterRawInputDevices(Raw[] a,uint count,uint size);
    class MouseRate:Forms.NativeWindow {
        public void Listen(){
            CreateHandle(new Forms.CreateParams{Parent=new IntPtr(-3)});
            try {
                var input=new Raw{page=1,usage=2,flags=256,target=Handle};
                if(!RegisterRawInputDevices(new[]{input},1,(uint)Marshal.SizeOf(input)))return;
                using(var timer=new Forms.Timer{Interval=1000}){
                    var sw=SW.StartNew();
                    timer.Tick+=delegate{mouseHz=(int)Math.Round(packets/sw.Elapsed.TotalSeconds);packets=0;sw.Restart();};
                    timer.Start();
                    Forms.Application.Run();
                }
            } finally { DestroyHandle(); }
        }
        protected override void WndProc(ref Forms.Message m){
            if(m.Msg==255)packets++;
            base.WndProc(ref m);
        }
    }
    [DllImport("wlanapi.dll")]static extern int WlanOpenHandle(int version,IntPtr reserved,out int negotiated,out IntPtr handle);
    [DllImport("wlanapi.dll")]static extern int WlanEnumInterfaces(IntPtr handle,IntPtr reserved,out IntPtr list);
    [DllImport("wlanapi.dll")]static extern int WlanQueryInterface(IntPtr handle,ref Guid id,int op,IntPtr reserved,out int len,out IntPtr ptr,IntPtr type);
    [DllImport("wlanapi.dll")]static extern void WlanFreeMemory(IntPtr p);
    [DllImport("wlanapi.dll")]static extern int WlanCloseHandle(IntPtr h,IntPtr p);
    static int Rssi(){
        IntPtr z=IntPtr.Zero,handle,list;int v;
        if(WlanOpenHandle(2,z,out v,out handle)!=0)return 0;
        try{
            if(WlanEnumInterfaces(handle,z,out list)!=0)return 0;
            try{
                for(int i=0;i<Marshal.ReadInt32(list);i++){
                    Guid id=(Guid)Marshal.PtrToStructure(IntPtr.Add(list,8+i*532),typeof(Guid));
                    IntPtr p;int n;
                    if(WlanQueryInterface(handle,ref id,0x10000102,z,out n,out p,z)==0){
                        try {
                            if(n < sizeof(int))continue;
                            int db=Marshal.ReadInt32(p);
                            if(db<0 && db>=-120)return db;
                        } finally { WlanFreeMemory(p); }
                    }
                }
            }finally{WlanFreeMemory(list);}
        }finally{WlanCloseHandle(handle,z);}
        return 0;
    }
    [ComImport,Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]class Enumerator{}
    [ComImport,Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface Devices {void Skip();void Default(int flow,int role,out Device device);}
    [ComImport,Guid("D666063F-1587-4E43-81F1-B948E807363F"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface Device {
        void Activate(ref Guid id,int ctx,IntPtr opts,[MarshalAs(UnmanagedType.IUnknown)]out object obj);
        void OpenPropertyStore(int access,out IntPtr store);
        void GetId([MarshalAs(UnmanagedType.LPWStr)]out string id);
    }
    [ComImport,Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"),InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface Peak {void Value(out float value);void Count(out int count);void Values(int count,[Out,MarshalAs(UnmanagedType.LPArray,SizeParamIndex=0)]float[] levels);}
    static volatile float peak=-1,left,right,hold;
    static volatile bool musicActive;
    static void Audio(){
        for(;;){
            if(!musicActive){Thread.Sleep(200);continue;}
            try{
                Devices devices = null;
                Device device = null;
                object meterObject = null;
                try {
                    devices = (Devices)new Enumerator();
                    devices.Default(0,1,out device);
                    Guid id=typeof(Peak).GUID;
                    device.Activate(ref id,23,IntPtr.Zero,out meterObject);
                    var meter=(Peak)meterObject;
                    int n;
                    meter.Count(out n);
                    if(n < 1)throw new InvalidOperationException("No audio channels");
                    var values = new float[n];
                    for(int i=0;i<400 && musicActive;i++){
                        float p;
                        meter.Value(out p);
                        meter.Values(n,values);
                        peak=Math.Max(p,peak*.84f);left=values[0];right=values[n>1?1:0];hold=Math.Max(p,hold*.998f);
                        Thread.Sleep(25);
                    }
                } finally {
                    if(meterObject != null)Marshal.ReleaseComObject(meterObject);
                    if(device != null)Marshal.ReleaseComObject(device);
                    if(devices != null)Marshal.ReleaseComObject(devices);
                }
            }catch{peak=-1;Thread.Sleep(1000);}
        }
    }
    static volatile string cpuTemp="--",ramTemp="--",gpuTemp="--",codex="--",claude="--";
    static volatile int db;
    internal sealed class CodexUsage {
        const int MaxAge = 90;
        public readonly double Used;
        public readonly long Reset, Observed;
        CodexUsage(double used,long reset,long observed){Used=used;Reset=reset;Observed=observed;}
        static Dictionary<string,object> Map(Dictionary<string,object> parent,string key){
            object value;
            return parent!=null && parent.TryGetValue(key,out value) ? value as Dictionary<string,object> : null;
        }
        static bool Number(Dictionary<string,object> map,string key,out double number){
            object value;
            number=0;
            if(map==null || !map.TryGetValue(key,out value) || value==null || value is string || value is bool)return false;
            return double.TryParse(Convert.ToString(value,CultureInfo.InvariantCulture),NumberStyles.Float,CultureInfo.InvariantCulture,out number)
                && !double.IsNaN(number) && !double.IsInfinity(number);
        }
        public static CodexUsage Parse(Dictionary<string,object> result,long now) {
            var limits=Map(Map(result,"rateLimitsByLimitId"),"codex");
            if(limits==null){
                limits=Map(result,"rateLimits");
                object id;
                if(limits==null || !limits.TryGetValue("limitId",out id) || !object.Equals(id,"codex"))return null;
            }
            foreach(var name in new[]{"primary","secondary"}){
                var window=Map(limits,name);
                double minutes,used,reset;
                if(Number(window,"windowDurationMins",out minutes) && minutes==300 &&
                    Number(window,"usedPercent",out used) && used>=0 && used<=100 &&
                    Number(window,"resetsAt",out reset) && reset>now && reset<=now+18060)
                    return new CodexUsage(used,(long)reset,now);
            }
            return null;
        }
        public static string Display(CodexUsage snapshot,long now,bool stale) {
            if(snapshot==null)return stale?"stale":"--";
            if(now>=snapshot.Reset || now-snapshot.Observed>=MaxAge)return "stale";
            var left=100-snapshot.Used;
            return (left==0?0:Math.Max(1,Math.Round(left))).ToString(CultureInfo.InvariantCulture)+"%";
        }
    }
    static CodexUsage codexSnapshot;
    static bool codexPreviouslyRead;
    static string CodexExecutable(){
        foreach(var process in Process.GetProcessesByName("codex")){
            using(process)try{
                var path=process.MainModule.FileName;
                if(string.Equals(Path.GetFileName(Path.GetDirectoryName(path)),"resources",StringComparison.OrdinalIgnoreCase))return path;
            }catch{}
        }
        foreach(var entry in (Environment.GetEnvironmentVariable("PATH")??"").Split(';')){
            if(string.IsNullOrWhiteSpace(entry))continue;
            var path=Path.Combine(entry.Trim('"'),"codex.exe");
            if(File.Exists(path))return path;
        }
        return null;
    }
    static Dictionary<string,object> ReadResponse(Process process,JavaScriptSerializer json,int id,SW timer){
        while(timer.ElapsedMilliseconds<8000){
            var line=process.StandardOutput.ReadLineAsync();
            if(!line.Wait(Math.Max(1,8000-(int)timer.ElapsedMilliseconds)) || line.Result==null)return null;
            var response=json.Deserialize<Dictionary<string,object>>(line.Result);
            object got,result;
            if(response.TryGetValue("id",out got) && object.Equals(got,id))
                return response.TryGetValue("result",out result)?result as Dictionary<string,object>:null;
        }
        return null;
    }
    static CodexUsage ReadCodexUsage(){
        var binary=CodexExecutable();
        if(binary==null)return null;
        var settings=new ProcessStartInfo(binary,"app-server"){
            CreateNoWindow=true,UseShellExecute=false,RedirectStandardInput=true,RedirectStandardOutput=true,RedirectStandardError=true
        };
        using(var process=Process.Start(settings)){
            try{
                process.BeginErrorReadLine();
                var json=new JavaScriptSerializer();
                var timer=SW.StartNew();
                var input=process.StandardInput;
                input.AutoFlush=true;
                input.WriteLine("{\"id\":1,\"method\":\"initialize\",\"params\":{\"clientInfo\":{\"name\":\"yasb_clock\",\"version\":\"1.0\"}}}");
                if(ReadResponse(process,json,1,timer)==null)return null;
                input.WriteLine("{\"method\":\"initialized\"}");
                input.WriteLine("{\"id\":2,\"method\":\"account/rateLimits/read\"}");
                return CodexUsage.Parse(ReadResponse(process,json,2,timer),DateTimeOffset.UtcNow.ToUnixTimeSeconds());
            }finally{if(!process.HasExited)try{process.Kill();}catch(InvalidOperationException){}}
        }
    }
    static void PollCodexUsage(){
        long retryAt=0;
        for(;;){
            var now=DateTimeOffset.UtcNow.ToUnixTimeSeconds();
            codex=CodexUsage.Display(codexSnapshot,now,codexPreviouslyRead);
            if(now>=retryAt && (codexSnapshot==null || now>=codexSnapshot.Reset || now-codexSnapshot.Observed>=30)){
                retryAt=now+30;
                try{
                    var snapshot=ReadCodexUsage();
                    if(snapshot!=null){codexSnapshot=snapshot;codexPreviouslyRead=true;}
                }catch{}
            }
            codex=CodexUsage.Display(codexSnapshot,DateTimeOffset.UtcNow.ToUnixTimeSeconds(),codexPreviouslyRead);
            Thread.Sleep(5000);
        }
    }
    static void Background(ThreadStart action){new Thread(action){IsBackground=true}.Start();}
    static void StartSensors(string mode){
        bool cycle=mode=="Cycle";
        if(mode=="Polling"||cycle)Background(new MouseRate().Listen);
        if(mode=="Music"||cycle)Background(Audio);
        if(mode=="Micro")Background(ReadMicrophone);
        if(mode=="Visualiser"){Background(ReadMusicSpectrum);return;}
        if(mode=="Clock & AI"||cycle)Background(PollCodexUsage);
        if(!cycle && mode!="Polling" && !mode.StartsWith("Network") &&
            mode!="Clock & AI" && mode!="System & Temp")return;
        Background(delegate{
            for(int i=0;;i++){
                if(mode=="Polling"||cycle){
                    var dc=GetDC(IntPtr.Zero);
                    hz=GetDeviceCaps(dc,116);
                    ReleaseDC(IntPtr.Zero,dc);
                }
                if(mode.StartsWith("Network")||cycle)try{db=Rssi();}catch{}
                if(i%15==0&&(mode=="Clock & AI"||cycle)){
                    try{
                        var raw=Local("claude-status.json",600);
                        var m=Regex.Match(raw,"\"five_hour\"\\s*:\\s*\\{[^}]*\"used_percentage\"\\s*:\\s*([\\d.]+)");
                        claude=m.Success?(100-Math.Round(double.Parse(m.Groups[1].Value,System.Globalization.CultureInfo.InvariantCulture)))+" %":"--";
                    }catch{}
                }
                if(i%3==0&&(mode=="System & Temp"||cycle)){
                    cpuTemp=ramTemp=gpuTemp="--";
                    try{
                        using(var query=new ManagementObjectSearcher(@"root\LibreHardwareMonitor","SELECT * FROM Sensor WHERE SensorType='Temperature'"))
                        using(var results=query.Get())
                        foreach(ManagementObject item in results)
                        using(item){
                            string key=(item["Identifier"]+" "+item["Name"]).ToLowerInvariant();
                            string value=Math.Round(Convert.ToDouble(item["Value"]))+"C";
                            if(key.Contains("cpu"))cpuTemp=value;
                            if(key.Contains("gpu"))gpuTemp=value;
                            if(key.Contains("dimm")||key.Contains("ram/"))ramTemp=value;
                        }
                    }catch{}
                }
                Thread.Sleep(2000);
            }
        });
    }
}
