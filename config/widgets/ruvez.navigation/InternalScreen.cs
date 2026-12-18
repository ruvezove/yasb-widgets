using System;
using System.Runtime.InteropServices;
using System.Collections.Generic;
using System.Text;
using System.Text.RegularExpressions;

internal static class InternalScreen {
    // Win32 wingdi.h/displayconfig.h, naturally aligned on x64.
    [StructLayout(LayoutKind.Sequential)] internal struct Luid { public uint low; public int high; }
    [StructLayout(LayoutKind.Sequential)] internal struct Source { public Luid adapter; public uint id, mode, status; }
    [StructLayout(LayoutKind.Sequential)] internal struct Target {
        public Luid adapter;
        public uint id, mode, technology, rotation, scaling, rateNum, rateDen, scan, available, status;
    }
    [StructLayout(LayoutKind.Sequential)] internal struct Path { public Source source; public Target target; public uint flags; }
    [StructLayout(LayoutKind.Explicit,Size=64)] internal struct Mode { [FieldOffset(0)] public uint kind; }
    [StructLayout(LayoutKind.Sequential)] internal struct Header { public uint type,size; public Luid adapter; public uint id; }
    [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)] internal struct SourceName {
        public Header header;
        [MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)] public string name;
    }
    [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)] internal struct TargetName {
        public Header header;
        public uint flags,technology;
        public ushort manufacturer,product;
        public uint connector;
        [MarshalAs(UnmanagedType.ByValTStr,SizeConst=64)] public string friendly;
        [MarshalAs(UnmanagedType.ByValTStr,SizeConst=128)] public string devicePath;
    }

    [DllImport("user32.dll")] static extern int GetDisplayConfigBufferSizes(uint flags, out uint paths, out uint modes);
    [DllImport("user32.dll")] static extern int QueryDisplayConfig(uint flags, ref uint paths, [Out] Path[] pathArray, ref uint modes, [Out] Mode[] modeArray, IntPtr topology);
    [DllImport("user32.dll",EntryPoint="DisplayConfigGetDeviceInfo")] static extern int GetSource(ref SourceName packet);
    [DllImport("user32.dll",EntryPoint="DisplayConfigGetDeviceInfo")] static extern int GetTarget(ref TargetName packet);

    const uint ActivePaths=2, VirtualAware=16, PathActive=1, PathSupportsVirtualMode=8;
    static bool BuiltIn(uint technology) { return technology==6 || technology==11 || technology==13 || technology==0x80000000; }
    static bool SameSource(Source a, Source b) { return a.adapter.low==b.adapter.low && a.adapter.high==b.adapter.high && a.id==b.id; }
    static bool SameCloneGroup(Path a, Path b) {
        if ((a.flags&PathSupportsVirtualMode)==0 || (b.flags&PathSupportsVirtualMode)==0) return false;
        uint g=a.source.mode&65535;
        return g!=65535 && g==(b.source.mode&65535);
    }
    static Header Request(uint kind, Type type, Luid adapter, uint id) {
        return new Header { type=kind,size=(uint)Marshal.SizeOf(type),adapter=adapter,id=id };
    }
    static string GetGdi(Path p) {
        var info=new SourceName { header=Request(1,typeof(SourceName),p.source.adapter,p.source.id) };
        return GetSource(ref info)==0 ? info.name : null;
    }
    static string GetModel(Path p) {
        var info=new TargetName { header=Request(2,typeof(TargetName),p.target.adapter,p.target.id) };
        return GetTarget(ref info)==0 && BuiltIn(info.technology) ? info.friendly ?? "" : "";
    }
    static bool Active(Path p) { return (p.flags&PathActive)!=0; }
    static bool GdiName(string s) { return s!=null && Regex.IsMatch(s,@"\A\\\\\.\\DISPLAY[1-9][0-9]*\z",RegexOptions.CultureInvariant); }
    static string Choose(Path[] paths, Func<Path,string> name, out int chosen, out string screen) {
        chosen=-1; screen="";
        for(int i=0;i<paths.Length;i++) {
            Path p=paths[i];
            if (!Active(p) || p.target.available==0 || !BuiltIn(p.target.technology)) continue;
            if(chosen!=-1) return "multiple-internal";
            chosen=i;
        }
        if(chosen==-1) return "no-active-internal";
        Path candidate=paths[chosen];
        string candidateName=name(candidate);
        if(!GdiName(candidateName)) return "internal-source-name-unavailable";
        for(int i=0;i<paths.Length;i++) {
            if(i==chosen || !Active(paths[i])) continue;
            Path p=paths[i];
            if(SameSource(p.source,candidate.source) || SameCloneGroup(p,candidate)) return "clone-source";
            string other=name(p);
            if(!GdiName(other)) return "ambiguous-source";
            if(String.Equals(candidateName,other,StringComparison.OrdinalIgnoreCase)) return "clone-source";
        }
        screen=candidateName; return "internal-display";
    }
    static string JsonString(string s) {
        var b=new StringBuilder().Append('"');
        foreach(char c in s) {
            if(c=='"' || c=='\\') b.Append('\\').Append(c);
            else if(Char.IsControl(c) || c>=127) b.Append("\\u").Append(((int)c).ToString("x4"));
            else b.Append(c);
        }
        return b.Append('"').ToString();
    }
    static void Output(bool ok, string screen, string model, string reason) {
        Console.WriteLine("{\"status\":\""+(ok?"ok":"unavailable")+"\",\"screen\":"+JsonString(screen)+",\"model\":"+JsonString(model)+",\"reason\":"+JsonString(reason)+"}");
    }
    internal static bool TryDetect(out string screen, out string reason) {
        string ignored; return TryDetect(out screen,out reason,out ignored);
    }
    internal static bool TryDetect(out string screen, out string reason, out string model) {
        screen=""; model="";
        for(int attempts=0; attempts<4; attempts++) {
            uint n,m,flags=ActivePaths|VirtualAware;
            int rc=GetDisplayConfigBufferSizes(flags,out n,out m);
            if(rc!=0 || n==0 || n>4096 || m>16384) { reason="display-config-"+(rc!=0?rc.ToString():"unavailable"); return false; }
            Path[] paths=new Path[n]; Mode[] modes=new Mode[m];
            rc=QueryDisplayConfig(flags,ref n,paths,ref m,modes,IntPtr.Zero);
            if(rc==122) continue;
            if(rc!=0) { reason="display-query-"+rc; return false; }
            Array.Resize(ref paths,(int)n);
            int index;
            reason=Choose(paths,GetGdi,out index,out screen);
            if(reason=="internal-display") { model=GetModel(paths[index]); return true; }
            return false;
        }
        reason="topology-changing";
        return false;
    }
    static void Run() {
        for(int attempts=0; attempts<4; attempts++) {
            uint n,m,flags=ActivePaths|VirtualAware;
            int rc=GetDisplayConfigBufferSizes(flags,out n,out m);
            if(rc!=0 || n==0 || n>4096 || m>16384) { Output(false,"","","display-config-"+(rc!=0?rc.ToString():"unavailable")); return; }
            Path[] p=new Path[n]; Mode[] modes=new Mode[m];
            rc=QueryDisplayConfig(flags,ref n,p,ref m,modes,IntPtr.Zero);
            if(rc==122) continue;
            if(rc!=0) { Output(false,"","","display-query-"+rc); return; }
            Array.Resize(ref p,(int)n);
            int index; string screen;
            string reason=Choose(p,GetGdi,out index,out screen);
            bool ok=reason=="internal-display";
            Output(ok,screen,ok ? GetModel(p[index]) : "",reason); return;
        }
        Output(false,"","","topology-changing");
    }
    static Path Fixture(uint id,uint tech,uint group=65535,uint available=1) {
        return new Path {source=new Source{id=id,mode=group},target=new Target{technology=tech,available=available},flags=PathActive|PathSupportsVirtualMode};
    }
    static void Test(string expected, Func<Path,string> read, params Path[] paths) {
        int chosen; string screen; string actual=Choose(paths,read,out chosen,out screen);
        if(expected!=actual || (expected=="internal-display")!=GdiName(screen)) throw new Exception(expected+" != "+actual);
    }
    static void SelfTest() {
        Func<Path,string> fake=p=>@"\\.\DISPLAY"+p.source.id;
        Path a=Fixture(1,11);
        Test("internal-display",fake,a);
        Test("internal-display",fake,Fixture(3,5),a,Fixture(5,17));
        Test("internal-display",fake,Fixture(1,6));
        Test("internal-display",fake,Fixture(1,13));
        Test("internal-display",fake,Fixture(1,0x80000000));
        Test("no-active-internal",fake,Fixture(3,5),Fixture(5,17),Fixture(8,11,65535,0));
        Test("multiple-internal",fake,a,Fixture(3,6));
        Test("clone-source",fake,a,Fixture(1,5));
        Test("clone-source",fake,Fixture(1,11,3),Fixture(3,5,3));
        Test("clone-source",p=>@"\\.\DISPLAY3",a,Fixture(3,5));
        Test("internal-source-name-unavailable",p=>"fake\\DISPLAY1",a);
        Test("ambiguous-source",p=>p.source.id==1 ? fake(p):null,a,Fixture(3,5));
        if(Marshal.SizeOf(typeof(Path))!=72 || Marshal.SizeOf(typeof(Mode))!=64 ||
           Marshal.SizeOf(typeof(SourceName))!=84 || Marshal.SizeOf(typeof(TargetName))!=420) throw new Exception("Win32 ABI");
        Console.WriteLine("12 selection fixtures + 4 ABI sizes passed");
    }
    static int Main(string[] args) {
        try {
            if(args.Length==1 && args[0]=="self-test") { SelfTest(); return 0; }
            if(args.Length!=0) { Output(false,"","","invalid-arguments"); return 2; }
            Run(); return 0;
        } catch(Exception) { Output(false,"","","detector-error"); return 1; }
    }
}

