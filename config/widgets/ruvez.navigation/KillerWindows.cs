using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text;
using System.Web.Script.Serialization;

static class KillerWindows {
    const uint Query = 0x1000, Terminate = 1, Synchronize = 0x100000, TokenQuery = 8;
    const uint Medium = 0x2000, MediumPlus = 0x2100;
    static readonly uint Session = (uint)Process.GetCurrentProcess().SessionId;
    static readonly uint Self = (uint)Process.GetCurrentProcess().Id;
    static readonly string Owner = WindowsIdentity.GetCurrent().User.Value;
    static readonly string WindowsPath = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
    static readonly string ProfilePath = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
    static readonly string ProgramFiles = Environment.GetEnvironmentVariable("ProgramW6432") ?? Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
    static readonly string ProgramFiles86 = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86);
    static readonly HashSet<string> Protected = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
        "Explorer","dwm","csrss","winlogon","wininit","smss","lsass","lsaiso","services","svchost","System",
        "SystemSettings","ShellExperienceHost","StartMenuExperienceHost","SearchHost","LockApp","ApplicationFrameHost",
        "RuntimeBroker","SecurityHealthSystray","SecurityHealthService","ctfmon","TextInputHost","sihost","taskhostw",
        "conhost","OpenConsole","fontdrvhost","LogonUI","taskmgr","regedit","WmiPrvSE","dllhost","rundll32","consent",
        "yasb","yasbc","YASBLauncher","KeepDisplayLit","NavigationBridge","Screen","KillerWindows"
    };
    static readonly HashSet<string> ShellClass = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
        "Progman","WorkerW","Shell_TrayWnd","Shell_SecondaryTrayWnd","DV2ControlHost","MsgrIMEWindowClass",
        "MultitaskingViewFrame","Windows.UI.Core.CoreWindow"
    };
    struct Stamp { public uint Low, High; public ulong Value { get { return ((ulong)High << 32) | Low; } } }
    delegate bool EnumCallback(IntPtr hwnd, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumCallback cb, IntPtr data);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr hwnd, uint cmd);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr hwnd, uint flag);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr hwnd, StringBuilder value, int size);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr hwnd, StringBuilder value, int size);
    [DllImport("user32.dll")] static extern bool IsHungAppWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool ShowWindowAsync(IntPtr hwnd, int cmd);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll",EntryPoint="GetWindowLongPtrW",SetLastError=true)] static extern IntPtr GetWindowLongPtr(IntPtr hwnd,int index);
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    [DllImport("user32.dll")] static extern IntPtr GetDesktopWindow();
    [DllImport("user32.dll")] static extern IntPtr GetThreadDesktop(uint id);
    [DllImport("user32.dll")] static extern IntPtr OpenInputDesktop(uint flags, bool inherit, uint access);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr desktop);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern bool GetUserObjectInformation(IntPtr h, int index, StringBuilder value, uint size, out uint needed);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr hwnd, uint attr, out uint value, uint size);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
    [DllImport("kernel32.dll",SetLastError=true)] static extern IntPtr OpenProcess(uint access,bool inherit,uint id);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll")] static extern bool ProcessIdToSessionId(uint id,out uint session);
    [DllImport("kernel32.dll")] static extern bool GetProcessTimes(IntPtr h,out Stamp creation,out Stamp exit,out Stamp kernel,out Stamp user);
    [DllImport("kernel32.dll")] static extern bool IsProcessCritical(IntPtr h,out bool critical);
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h,uint flags,StringBuilder path,ref int size);
    [DllImport("kernel32.dll",SetLastError=true)] static extern bool TerminateProcess(IntPtr h,uint code);
    [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h,uint ms);
    [DllImport("advapi32.dll")] static extern bool OpenProcessToken(IntPtr process,uint access,out IntPtr token);
    [DllImport("advapi32.dll")] static extern bool GetTokenInformation(IntPtr token,int type,IntPtr value,int size,out int used);
    [DllImport("advapi32.dll")] static extern IntPtr GetSidSubAuthorityCount(IntPtr sid);
    [DllImport("advapi32.dll")] static extern IntPtr GetSidSubAuthority(IntPtr sid,uint index);

    class Row {
        public string id {get;set;} public string title {get;set;} public string app {get;set;}
        public bool hung {get;set;} public bool canTerminate {get;set;}
    }
    sealed class Target : IDisposable {
        public IntPtr ProcessHandle, Window;
        public uint Pid, Thread;
        public ulong Created;
        public string Title, App;
        public bool CanTerminate;
        public void Dispose() { if (ProcessHandle != IntPtr.Zero) CloseHandle(ProcessHandle); }
    }
    static string DesktopName(IntPtr desktop) {
        if (desktop == IntPtr.Zero) return "";
        var name = new StringBuilder(260); uint needed;
        return GetUserObjectInformation(desktop,2,name,(uint)name.Capacity*2,out needed) ? name.ToString() : "";
    }
    static bool Interactive() {
        if (Session == 0 || !String.Equals(DesktopName(GetThreadDesktop(GetCurrentThreadId())),"Default",StringComparison.OrdinalIgnoreCase)) return false;
        var desktop = OpenInputDesktop(0,false,1);
        if (desktop == IntPtr.Zero) return false;
        try { return String.Equals(DesktopName(desktop),"Default",StringComparison.OrdinalIgnoreCase); }
        finally { CloseDesktop(desktop); }
    }
    static bool GetTokenNumber(IntPtr token,int type,out uint n) {
        n=0; int bytes; var p=Marshal.AllocHGlobal(4);
        try { if(!GetTokenInformation(token,type,p,4,out bytes) || bytes!=4) return false; n=(uint)Marshal.ReadInt32(p); return true; }
        finally { Marshal.FreeHGlobal(p); }
    }
    static bool OrdinaryUser(IntPtr process) {
        IntPtr token;
        if(!OpenProcessToken(process,TokenQuery,out token)) return false;
        try {
            uint elevated,uiAccess,tokenSession;
            if(!GetTokenNumber(token,20,out elevated)||elevated!=0 || !GetTokenNumber(token,26,out uiAccess)||uiAccess!=0 || !GetTokenNumber(token,12,out tokenSession)||tokenSession!=Session) return false;
            using (var identity = new WindowsIdentity(token))
                if(identity.User==null || !String.Equals(identity.User.Value,Owner,StringComparison.Ordinal)) return false;
            int count;
            GetTokenInformation(token,25,IntPtr.Zero,0,out count);
            if(count<16 || count>65536) return false;
            var p=Marshal.AllocHGlobal(count);
            try {
                if(!GetTokenInformation(token,25,p,count,out count)) return false;
                var sid=Marshal.ReadIntPtr(p);
                if(sid==IntPtr.Zero) return false;
                var arity=Marshal.ReadByte(GetSidSubAuthorityCount(sid));
                if(arity==0) return false;
                var level=(uint)Marshal.ReadInt32(GetSidSubAuthority(sid,(uint)(arity-1)));
                return level==Medium || level==MediumPlus;
            } finally { Marshal.FreeHGlobal(p); }
        } catch { return false; }
        finally { CloseHandle(token); }
    }
    static bool Under(string path,string root) {
        return !String.IsNullOrEmpty(root) && path.StartsWith(root.TrimEnd((char)92)+(char)92,StringComparison.OrdinalIgnoreCase);
    }
    static bool EligiblePath(string fullName,string app) {
        if(Protected.Contains(app)) return false;
        try {
            string p = Path.GetFullPath(fullName);
            if (Under(p,WindowsPath) || Under(p,Path.Combine(ProfilePath,".config","yasb")) ||
                Under(p,Path.Combine(ProfilePath,"AppData","Local","YASB")) ||
                Under(p,Path.Combine(ProgramFiles,"YASB")) ||
                Under(p,Path.Combine(ProgramFiles86,"YASB")) ||
                p.IndexOf(((char)92)+"OpenAI.Codex_",StringComparison.OrdinalIgnoreCase)>=0) return false;
            // Conservative action scope: ordinary apps installed for this user or in Program Files.
            return Under(p,ProfilePath) || Under(p,ProgramFiles) || Under(p,ProgramFiles86);
        } catch { return false; }
    }
    static bool WindowIdentity(IntPtr w,out uint pid,out uint thread,out string title) {
        thread=0;pid=0;title="";
        if(w==IntPtr.Zero || w==GetShellWindow() || w==GetDesktopWindow() || !IsWindow(w) || !IsWindowVisible(w) ||
            GetAncestor(w,2)!=w || GetWindow(w,4)!=IntPtr.Zero) return false;
        long style=GetWindowLongPtr(w,-20).ToInt64();
        if((style & (0x80 | 0x08000000))!=0) return false;
        uint cloak;
        if(DwmGetWindowAttribute(w,14,out cloak,4)!=0 || cloak!=0) return false;
        var klass=new StringBuilder(256);
        if(GetClassName(w,klass,klass.Capacity)==0 || ShellClass.Contains(klass.ToString())) return false;
        var text=new StringBuilder(513);
        if(GetWindowText(w,text,text.Capacity)==0) return false;
        title=text.ToString().Trim();
        thread=GetWindowThreadProcessId(w,out pid);
        return title.Length>0 && thread!=0 && pid!=0 && pid!=Self;
    }
    static bool Inspect(IntPtr w,uint access,out Target target,out string reason) {
        target=null; reason="stale"; uint pid,thread,session; string title;
        if(!WindowIdentity(w,out pid,out thread,out title)) return false;
        reason="protected";
        if(!ProcessIdToSessionId(pid,out session)||session!=Session) return false;
        var h=OpenProcess(access|Query,false,pid);
        if(h==IntPtr.Zero) { reason="denied";return false; }
        try {
            Stamp created,exit,kernel,user;
            bool critical;
            if(!OrdinaryUser(h) || !IsProcessCritical(h,out critical) || critical) return false;
            int len=32768; var name=new StringBuilder(len);
            if(!QueryFullProcessImageName(h,0,name,ref len)) return false;
            var path=name.ToString();
            string app=Path.GetFileNameWithoutExtension(path);
            if(String.IsNullOrWhiteSpace(app) || Protected.Contains(app) || Under(path,WindowsPath)) return false;
            bool can=EligiblePath(path,app);
            if((access&Terminate)!=0 && !can) return false;
            reason="stale";
            if(!GetProcessTimes(h,out created,out exit,out kernel,out user) || exit.Value!=0 || created.Value==0) return false;
            uint currentPid,currentThread; string currentTitle;
            if(!WindowIdentity(w,out currentPid,out currentThread,out currentTitle)||currentPid!=pid||currentThread!=thread) return false;
            target=new Target { ProcessHandle=h,Window=w,Pid=pid,Thread=thread,Created=created.Value,Title=currentTitle,App=app,CanTerminate=can };
            h=IntPtr.Zero; return true;
        } finally { if(h!=IntPtr.Zero) CloseHandle(h); }
    }
    static string IdOf(Target t) {
        return String.Format(CultureInfo.InvariantCulture,"{0:X}:{1:X}:{2:X}",t.Window.ToInt64(),t.Pid,t.Created);
    }
    static bool Parse(string id,out IntPtr window,out uint pid,out ulong creation) {
        window=IntPtr.Zero;pid=0;creation=0;
        if(id==null || id.Length>48) return false;
        string[] p=id.Split(':');long hwnd;
        if(p.Length!=3 || !Int64.TryParse(p[0],NumberStyles.AllowHexSpecifier,CultureInfo.InvariantCulture,out hwnd) ||
            hwnd<=0 || (IntPtr.Size==4 && hwnd>Int32.MaxValue) ||
            !UInt32.TryParse(p[1],NumberStyles.AllowHexSpecifier,CultureInfo.InvariantCulture,out pid) || pid==0 ||
            !UInt64.TryParse(p[2],NumberStyles.AllowHexSpecifier,CultureInfo.InvariantCulture,out creation) || creation==0) return false;
        window=new IntPtr(hwnd); return true;
    }
    static object Failure(string code) { return new {ok=false,error=code}; }
    static object List() {
        var rows=new List<Row>(); var budget=Stopwatch.StartNew();
        EnumWindows(delegate(IntPtr w,IntPtr ignore) {
            if(rows.Count>=128 || budget.ElapsedMilliseconds>=2200) return false;
            Target t; string reason;
            if(Inspect(w,0,out t,out reason)) using(t) {
                bool can=t.CanTerminate;
                if(can) {
                    var test=OpenProcess(Terminate|Synchronize,false,t.Pid);
                    can=test!=IntPtr.Zero;
                    if(can) CloseHandle(test);
                }
                rows.Add(new Row {id=IdOf(t),title=t.Title,app=t.App,hung=IsHungAppWindow(w),canTerminate=can});
            }
            return true;
        },IntPtr.Zero);
        return new {ok=true,windows=rows};
    }
    static object Action(string verb,string id) {
        IntPtr w; uint pid; ulong created;
        if(!Parse(id,out w,out pid,out created)) return Failure("invalid");
        bool kill=verb=="terminate";
        Target t; string error;
        if(!Inspect(w,kill?(Terminate|Synchronize):0,out t,out error)) return Failure(error);
        using(t) {
            if(t.Pid!=pid || t.Created!=created) return Failure("stale");
            uint p,thread; string title;
            if(!Interactive() || !WindowIdentity(w,out p,out thread,out title) || p!=pid || thread!=t.Thread) return Failure("stale");
            if(!kill) {
                if(IsIconic(w)) ShowWindowAsync(w,9);
                if(GetForegroundWindow()!=w && !SetForegroundWindow(w)) return Failure("foreground");
                return new {ok=true};
            }
            if(!TerminateProcess(t.ProcessHandle,1)) return Failure("denied");
            uint waited=WaitForSingleObject(t.ProcessHandle,650);
            if(waited==uint.MaxValue) return Failure("failed");
            if(waited==258) return new {ok=true,pending=true};
            return new {ok=true};
        }
    }
    static int Main(string[] args) {
        Console.OutputEncoding=new UTF8Encoding(false);
        object result;
        try {
            if(args.Length==1 && args[0]=="list")
                result=Interactive() ? List() : Failure("protected");
            else if(args.Length==2 && (args[0]=="activate" || args[0]=="terminate"))
                result=Interactive() ? Action(args[0],args[1]) : Failure("protected");
            else result=Failure("invalid");
        } catch { result=Failure("failed"); }
        Console.WriteLine(new JavaScriptSerializer {MaxJsonLength=1048576}.Serialize(result));
        return 0;
    }
}


