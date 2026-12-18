using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Text.RegularExpressions;

internal static class NavigationBridge {
    [StructLayout(LayoutKind.Sequential)]
    struct Rect { public int left,top,right,bottom;
        public bool Valid {get{return right>left&&bottom>top;}}
        public bool Contains(Rect x){return x.Valid&&x.left>=left&&x.top>=top&&x.right<=right&&x.bottom<=bottom;}
        public bool Covers(Rect x){return Valid&&left<=x.left+1&&top<=x.top+1&&right>=x.right-1&&bottom>=x.bottom-1;}
        public bool Overlaps(Rect x){return Valid&&x.Valid&&left<x.right&&right>x.left&&top<x.bottom&&bottom>x.top;}
        public string Json(){return "{\"left\":"+left+",\"top\":"+top+",\"right\":"+right+",\"bottom\":"+bottom+"}";}
    }
    [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)]
    struct MonitorInfo { public uint size; public Rect monitor,work; public uint flags;
        [MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)] public string device;
    }
    [StructLayout(LayoutKind.Sequential)]
    struct AppBar {public uint size;public IntPtr hwnd;public uint callback,edge;public Rect rect;public IntPtr param;}
    [StructLayout(LayoutKind.Sequential)]
    struct Key {public ushort key,scan;public uint flags,time;public UIntPtr extra;}
    // Windows x64 INPUT union has sizeof 32 and begins at aligned offset 8.
    [StructLayout(LayoutKind.Explicit, Size=40)]
    struct Input {[FieldOffset(0)] public uint type;[FieldOffset(8)] public Key key;}
    [StructLayout(LayoutKind.Sequential)]
    struct TrustFile {public uint size;public IntPtr path,file,subject;}
    [StructLayout(LayoutKind.Sequential)]
    struct TrustData {public uint size;public IntPtr callback,sip;public uint ui,revocation,choice;
        public IntPtr file;public uint stateAction;public IntPtr state,url;public uint flags,uiContext;public IntPtr signatureSettings;
    }

    [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("A5CD92FF-29BE-454C-8D04-D82879FB3F1B")]
    interface IVirtualDesktopManager {
        [PreserveSig] int IsWindowOnCurrentVirtualDesktop(IntPtr hwnd,[MarshalAs(UnmanagedType.Bool)] out bool current);
    }

    delegate bool EnumWindow(IntPtr hwnd, IntPtr data);
    delegate bool EnumMonitor(IntPtr mon, IntPtr dc, IntPtr rect, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr dc,IntPtr clip,EnumMonitor callback,IntPtr data);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern bool GetMonitorInfo(IntPtr mon,ref MonitorInfo info);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr hwnd,uint flags);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumWindow callback, IntPtr ignored);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern IntPtr GetShellWindow();
    [DllImport("user32.dll")] static extern IntPtr GetDesktopWindow();
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool IsWindowEnabled(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr hwnd,uint relation);
    [DllImport("user32.dll")] static extern IntPtr GetLastActivePopup(IntPtr hwnd);
    [DllImport("user32.dll",EntryPoint="GetWindowLongPtrW")] static extern IntPtr GetWindowLongPtr(IntPtr hwnd,int index);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr hwnd,StringBuilder name,int max);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd,out uint pid);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hwnd,out Rect rect);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool ShowWindowAsync(IntPtr hwnd,int command);
    [DllImport("user32.dll")] static extern uint SendInput(uint count,Input[] inputs,int bytes);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll",EntryPoint="SystemParametersInfoW")] static extern bool SystemParametersInfo(uint action,uint param,out int value,uint flags);
    [DllImport("user32.dll")] static extern IntPtr OpenInputDesktop(uint flags,bool inheritable,uint access);
    [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr desktop);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern bool GetUserObjectInformation(IntPtr h,int idx,StringBuilder data,int len,out int needed);
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr dpiContext);
    [DllImport("shell32.dll")] static extern UIntPtr SHAppBarMessage(uint msg,ref AppBar data);
    [DllImport("dwmapi.dll",EntryPoint="DwmGetWindowAttribute")] static extern int DwmBounds(IntPtr hwnd,int attrib,out Rect rect,int bytes);
    [DllImport("dwmapi.dll",EntryPoint="DwmGetWindowAttribute")] static extern int DwmInt(IntPtr hwnd,int attrib,out uint value,int bytes);
    [DllImport("wintrust.dll",ExactSpelling=true)] static extern int WinVerifyTrust(IntPtr hwnd,ref Guid action,ref TrustData data);
    [DllImport("wintrust.dll",ExactSpelling=true)] static extern IntPtr WTHelperProvDataFromStateData(IntPtr state);
    [DllImport("wintrust.dll",ExactSpelling=true)] static extern IntPtr WTHelperGetProvSignerFromChain(IntPtr data,uint signer,[MarshalAs(UnmanagedType.Bool)]bool counterSigner,uint counterIndex);
    [DllImport("wintrust.dll",ExactSpelling=true)] static extern IntPtr WTHelperGetProvCertFromChain(IntPtr signer,uint index);

    [DllImport("user32.dll",SetLastError=true)] static extern IntPtr SendMessageTimeout(IntPtr hwnd,uint msg,IntPtr wp,IntPtr lp,uint flags,uint timeout,out IntPtr result);
    [DllImport("kernel32.dll",SetLastError=true)] static extern IntPtr OpenProcess(uint access,bool inherit,uint pid);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
    [DllImport("advapi32.dll",SetLastError=true)] static extern bool OpenProcessToken(IntPtr process,uint access,out IntPtr token);
    [DllImport("advapi32.dll",SetLastError=true)] static extern bool GetTokenInformation(IntPtr token,int cls,out int value,int size,out int written);
    const uint AppStyleTool=0x80,AppStyleApp=0x40000,AppStyleNoActivate=0x08000000;
    static readonly uint Self=(uint)Process.GetCurrentProcess().Id;
    static readonly HashSet<string> Actions=new HashSet<string>(new[]{"state","desktop","tasks","previous","next","back","click-to-do"},StringComparer.Ordinal);

    static string J(string value){return "\""+value.Replace("\\","\\\\").Replace("\"","\\\"")+"\"";}
    static string B(bool x){return x?"true":"false";}
    static int Emit(string status,string reason,string extra=""){Console.WriteLine("{\"status\":"+J(status)+",\"reason\":"+J(reason)+extra+"}");return status=="error"?1:0;}
    static string Class(IntPtr wnd){var s=new StringBuilder(128);return GetClassName(wnd,s,s.Capacity)>0?s.ToString():"";}
    static uint Pid(IntPtr wnd){uint pid;GetWindowThreadProcessId(wnd,out pid);return pid;}
    static string ProcessPath(uint pid){
        try {using(var p=Process.GetProcessById((int)pid))return p.MainModule.FileName;}
        catch {return "";}
    }
    static bool ExeEquals(string a,string b){return String.Equals(a,b,StringComparison.OrdinalIgnoreCase);}
    static bool Own(IntPtr wnd) {
        uint pid=Pid(wnd);
        if(pid==Self)return true;
        return pid!=0 && ExeEquals(ProcessPath(pid),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),"YASB","yasb.exe"));
    }
    static bool Shell(IntPtr wnd,string cls) {
        return wnd==GetDesktopWindow()||wnd==GetShellWindow()||
            cls=="Progman"||cls=="WorkerW"||cls=="Shell_TrayWnd"||cls=="Shell_SecondaryTrayWnd"||
            cls=="MultitaskingViewFrame"||cls=="TaskSwitcherWnd"||cls=="XamlExplorerHostIslandWindow";
    }
    static bool DefaultInputDesktop() {
        IntPtr desktop=OpenInputDesktop(0,false,1);
        if(desktop==IntPtr.Zero)return false;
        try {int needed;var s=new StringBuilder(64);return GetUserObjectInformation(desktop,2,s,s.Capacity*2,out needed)&&s.ToString()=="Default";}
        finally {CloseDesktop(desktop);}
    }
    static bool Cloaked(IntPtr wnd) {uint value;return DwmInt(wnd,14,out value,4)!=0||value!=0;}
    static bool Fullscreen(IntPtr wnd,IntPtr monitor,Rect bounds) {
        if(wnd==IntPtr.Zero||!IsWindowVisible(wnd)||IsIconic(wnd)||Shell(wnd,Class(wnd))||Own(wnd)||Cloaked(wnd)
            ||MonitorFromWindow(wnd,0)!=monitor)return false;
        uint cloak;
        if(DwmInt(wnd,14,out cloak,4)==0&&cloak!=0)return false;
        Rect frame;
        if(DwmBounds(wnd,9,out frame,16)!=0&&!GetWindowRect(wnd,out frame))return true; // cannot safely overlay
        return frame.Covers(bounds);
    }
    static bool TryMonitor(string screen,out IntPtr handle,out MonitorInfo current) {
        IntPtr match=IntPtr.Zero; MonitorInfo result=new MonitorInfo();int count=0;
        EnumDisplayMonitors(IntPtr.Zero,IntPtr.Zero,delegate(IntPtr h,IntPtr dc,IntPtr rect,IntPtr unused){
            var info=new MonitorInfo{size=(uint)Marshal.SizeOf(typeof(MonitorInfo))};
            if(GetMonitorInfo(h,ref info)&&String.Equals(info.device,screen,StringComparison.Ordinal)){
                result=info;match=h;count++;
            }return true;
        },IntPtr.Zero);
        handle=match;current=result;
        return count==1&&result.monitor.Contains(result.work);
    }
    static bool TryState(out string screen,out MonitorInfo info,out bool full,out string reason) {
        string ignored; return TryState(out screen,out info,out full,out reason,out ignored);
    }
    static bool TryState(out string screen,out MonitorInfo info,out bool full,out string reason,out string model) {
        screen="";model="";info=new MonitorInfo();full=false;reason="desktop-not-interactive";
        if(!DefaultInputDesktop())return false;
        if(!InternalScreen.TryDetect(out screen,out reason,out model))return false;
        IntPtr h;
        if(!TryMonitor(screen,out h,out info)){reason="internal-monitor-mismatch";return false;}
        IntPtr fg=GetForegroundWindow();
        if(fg==IntPtr.Zero){reason="foreground-unavailable";return false;}
        full=Fullscreen(fg,h,info.monitor);
        return true;
    }
    static int State() {
        string screen,reason,model;MonitorInfo info;bool full;
        if(!TryState(out screen,out info,out full,out reason,out model))return Emit("unavailable",reason);
        var task=new AppBar{size=(uint)Marshal.SizeOf(typeof(AppBar))};
        bool hide=(SHAppBarMessage(4,ref task).ToUInt64()&1)!=0;
        // ABM_GETTASKBARPOS gives system taskbar; workArea remains authoritative for other bars.
        task=new AppBar{size=(uint)Marshal.SizeOf(typeof(AppBar))};
        bool located=SHAppBarMessage(5,ref task)!=UIntPtr.Zero&&task.rect.Overlaps(info.monitor);
        int animation;
        bool reduce=!SystemParametersInfo(0x1042,0,out animation,0)||animation==0;
        var back = full ? "" : BackToken(GetForegroundWindow(),info.device);
        return Emit("ok","internal-display",",\"screen\":"+J(screen)+",\"monitor\":"+info.monitor.Json()+
            ",\"friendlyScreen\":"+J(model)+",\"backSupported\":"+B(back.Length>0)+",\"backToken\":"+J(back)+
            ",\"workArea\":"+info.work.Json()+",\"taskbar\":"+(located?task.rect.Json():"null")+
            ",\"taskbarAutoHide\":"+B(hide)+",\"fullscreen\":"+B(full)+",\"reducedMotion\":"+B(reduce));
    }
    static void Release(object o){if(o!=null&&Marshal.IsComObject(o))Marshal.ReleaseComObject(o);}
    static IVirtualDesktopManager DesktopManager() {
        return (IVirtualDesktopManager)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("AA509086-5CA9-4C25-8F95-589D3C07B48A")));
    }
    static bool CurrentDesktop(IVirtualDesktopManager d,IntPtr wnd) {
        bool current;return d.IsWindowOnCurrentVirtualDesktop(wnd,out current)==0&&current;
    }
    struct Record {public IntPtr handle;public uint pid;public long started;}
    static bool Eligible(IVirtualDesktopManager d,IntPtr wnd) {
        if(wnd==IntPtr.Zero||!IsWindow(wnd)||!IsWindowVisible(wnd)||!IsWindowEnabled(wnd)||GetWindow(wnd,4)!=IntPtr.Zero||
           Shell(wnd,Class(wnd))||Own(wnd)||Cloaked(wnd)||!CurrentDesktop(d,wnd))return false;
        uint style=unchecked((uint)GetWindowLongPtr(wnd,-20).ToInt64());
        return (style&AppStyleNoActivate)==0&&((style&AppStyleTool)==0||(style&AppStyleApp)!=0);
    }
    static long Started(uint pid) {
        try {using(var p=Process.GetProcessById((int)pid))return p.StartTime.ToUniversalTime().Ticks;}
        catch{return 0;}
    }
    static Record Select(List<Record> list,IntPtr fg,bool previous) {
        list.Sort(delegate(Record a,Record b){
            int cmp=a.started.CompareTo(b.started);
            if(cmp!=0)return cmp;
            cmp=a.pid.CompareTo(b.pid);
            return cmp!=0?cmp:a.handle.ToInt64().CompareTo(b.handle.ToInt64());
        });
        if(list.Count==0)return new Record();
        int idx=list.FindIndex(delegate(Record r){return r.handle==fg;});
        if(idx<0)return previous?list[list.Count-1]:list[0];
        if(list.Count==1)return new Record();
        return list[(idx+(previous?list.Count-1:1))%list.Count];
    }
    static string Activate(Func<bool> valid,Func<bool> attempt,Func<bool> confirmed) {
        if(!valid())return "window-changed";
        if(!attempt())return "foreground-denied";
        if(!confirmed())return "foreground-not-confirmed";
        return "window-activated";
    }
    static string RecordId(Record r) {
        return r.handle.ToInt64()+"-"+r.pid+"-"+r.started;
    }
    static void ReuseSequence(List<Record> list,IntPtr fg,string token,long now) {
        if(String.IsNullOrEmpty(token)||token.Length>2500)return;
        string[] parts=token.Split(';'); long at,handle;
        if(parts.Length!=3||!Int64.TryParse(parts[0],out at)||!Int64.TryParse(parts[1],out handle)
            ||handle!=fg.ToInt64()||at<now-TimeSpan.FromSeconds(6).Ticks||at>now)return;
        var ordered=new List<Record>();
        var ids=new HashSet<string>(StringComparer.Ordinal);
        var saved=parts[2].Split(',');
        int current=list.FindIndex(delegate(Record row){return row.handle==fg;});
        if(current<0||Array.IndexOf(saved,RecordId(list[current]))<0)return;
        foreach(string id in saved) {
            if(!ids.Add(id))continue;
            int i=list.FindIndex(delegate(Record row){return RecordId(row)==id;});
            if(i>=0)ordered.Add(list[i]);
        }
        foreach(Record row in list)if(ids.Add(RecordId(row)))ordered.Add(row);
        list.Clear();
        list.AddRange(ordered);
    }
    static string SequenceToken(List<Record> list,IntPtr foreground,long now) {
        var ids=new List<string>();
        foreach(Record row in list)ids.Add(RecordId(row));
        return now+";"+foreground.ToInt64()+";"+String.Join(",",ids);
    }
    static Record Adjacent(List<Record> list,IntPtr fg,bool previous) {
        if(list.Count==0)return new Record();
        int index=list.FindIndex(delegate(Record row){return row.handle==fg;});
        if(index<0)return previous?list[0]:list[list.Count-1];
        if(list.Count<2)return new Record();
        return list[(index+(previous?1:list.Count-1))%list.Count];
    }
    static int Switch(bool previous,string token) {
        if(ModifiersPressed()||!DefaultInputDesktop())return Emit("blocked","modifiers-or-desktop-changed");
        IVirtualDesktopManager d=DesktopManager();
        try {
            IntPtr fg=GetForegroundWindow();
            var list=new List<Record>();
            if(!EnumWindows(delegate(IntPtr wnd,IntPtr unused) {
                try {
                if(!Eligible(d,wnd))return true;
                uint pid=Pid(wnd);long started=Started(pid);
                if(started!=0)list.Add(new Record{handle=wnd,pid=pid,started=started});
                } catch(COMException) {return true;}
                return list.Count<48;
            },IntPtr.Zero)&&list.Count<48)return Emit("unavailable","window-enumeration-failed");
            ReuseSequence(list,fg,token,DateTime.UtcNow.Ticks);
            Record chosen=Adjacent(list,fg,previous);
            if(chosen.handle==IntPtr.Zero)return Emit("unavailable","no-other-window");
            string reason=FocusRecord(d,fg,chosen);
            if(reason=="window-changed" && GetForegroundWindow()==fg && DefaultInputDesktop()) {
                list.RemoveAll(delegate(Record row){return row.handle==chosen.handle;});
                chosen=Adjacent(list,fg,previous);
                if(chosen.handle!=IntPtr.Zero)reason=FocusRecord(d,fg,chosen);
            }
            if(reason=="foreground-denied" && list.Count==2 && GetForegroundWindow()==fg)
                return previous?Chord("native-previous-fallback",18,9):Chord("native-next-fallback",18,16,9);
            if(reason!="window-activated")return Emit("blocked",reason);
            if(IsIconic(chosen.handle)&&!ShowWindowAsync(chosen.handle,9))return Emit("blocked","restore-denied");
            return Emit("ok",reason,",\"switchToken\":"+J(SequenceToken(list,chosen.handle,DateTime.UtcNow.Ticks)));
        } finally {Release(d);}
    }
    static string FocusRecord(IVirtualDesktopManager d,IntPtr fg,Record chosen) {
        return Activate(
                delegate{return DefaultInputDesktop()&&GetForegroundWindow()==fg&&Eligible(d,chosen.handle)&&Pid(chosen.handle)==chosen.pid&&Started(chosen.pid)==chosen.started;},
                delegate{return SetForegroundWindow(chosen.handle);},
                delegate{return ConfirmForeground(fg,chosen.handle);});
    }
    static bool ConfirmForeground(IntPtr original,IntPtr target) {
        for(int i=0;i<=10;i++) {
            var current=GetForegroundWindow();
            if(current==target)return true;
            if(current!=original && current!=IntPtr.Zero)return false;
            if(i<10)System.Threading.Thread.Sleep(10);
        }
        return false;
    }
    static int Desktop() {
        if(!DefaultInputDesktop())return Emit("blocked","desktop-changed");
        object raw=Activator.CreateInstance(Type.GetTypeFromProgID("Shell.Application",true));
        try {dynamic shell=raw;shell.MinimizeAll();return Emit("ok","minimize-all-requested");}
        finally{Release(raw);}
    }
    static Input KeyEvent(ushort code,bool up) {return new Input{type=1,key=new Key{key=code,flags=up?2u:0u}};}
    static bool ModifiersPressed(){
        foreach(int k in new[]{9,16,17,18,91,92,160,161,162,163,164,165})
            if((GetAsyncKeyState(k)&0x8000)!=0)return true;
        return false;
    }
    static Input[] BuildChord(ushort[] codes) {
        var keys=new Input[codes.Length*2];
        for(int i=0;i<codes.Length;i++) {
            keys[i]=KeyEvent(codes[i],false);
            keys[keys.Length-1-i]=KeyEvent(codes[i],true);
        }
        return keys;
    }
    static Input[] ReleaseTail(Input[] keys,int sent) {
        int size=keys.Length/2;
        int first=sent<=size ? keys.Length-sent : sent;
        var release=new Input[keys.Length-first];
        Array.Copy(keys,first,release,0,release.Length);
        return release;
    }
    static int Chord(string result,params ushort[] codes) {return DispatchChord(result,null,codes);}
    static int DispatchChord(string result,Func<int> onNoKey,params ushort[] codes) {
        if(ModifiersPressed()||!DefaultInputDesktop())return Emit("blocked","modifiers-or-desktop-changed");
        Input[] keys=BuildChord(codes);
        int size=Marshal.SizeOf(typeof(Input));
        uint sent=SendInput((uint)keys.Length,keys,size);
        if(sent==keys.Length)return Emit("ok",result);
        if(sent==0 && onNoKey!=null && !ModifiersPressed() && DefaultInputDesktop())return onNoKey();
        var release=ReleaseTail(keys,(int)sent);
        if(release.Length!=0)SendInput((uint)release.Length,release,size);
        return Emit("blocked","shortcut-input-denied");
    }
    static int Tasks() {return Chord("task-view-requested",91,9);}
    static bool Explorer(IntPtr wnd) {
        return IsWindow(wnd)&&IsWindowEnabled(wnd)&&IsWindowVisible(wnd)&&Class(wnd)=="CabinetWClass"
            &&GetLastActivePopup(wnd)==wnd&&ExeEquals(ProcessPath(Pid(wnd)),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"explorer.exe"));
    }
    static bool NormalToken(uint pid) {
        IntPtr process=OpenProcess(0x1000,false,pid), token=IntPtr.Zero;
        if(process==IntPtr.Zero)return false;
        try {
            int elevated,written;
            return OpenProcessToken(process,8,out token)
                &&GetTokenInformation(token,20,out elevated,4,out written)&&written==4&&elevated==0;
        } finally {
            if(token!=IntPtr.Zero)CloseHandle(token);
            CloseHandle(process);
        }
    }
    static string BrowserPublisher(string cls,string path,string[] roots) {
        if(String.IsNullOrEmpty(path))return "";
        var local=Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        if(cls=="Chrome_WidgetWin_1"&&!String.IsNullOrEmpty(local)
            &&ExeEquals(path,Path.Combine(local,"Google","Chrome","Application","chrome.exe")))return "Google LLC";
        foreach(string root in roots) {
            if(String.IsNullOrEmpty(root))continue;
            if(cls=="Chrome_WidgetWin_1"&&ExeEquals(path,Path.Combine(root,"Google","Chrome","Application","chrome.exe")))return "Google LLC";
            if(cls=="Chrome_WidgetWin_1"&&ExeEquals(path,Path.Combine(root,"Microsoft","Edge","Application","msedge.exe")))return "Microsoft Corporation";
            if(cls=="MozillaWindowClass"&&ExeEquals(path,Path.Combine(root,"Mozilla Firefox","firefox.exe")))return "Mozilla Corporation";
        }
        return "";
    }
    static string BrowserPublisher(string cls,string path) {
        return BrowserPublisher(cls,path,new[]{Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86)});
    }
    static string BackToken(IntPtr fg,string screen) {
        if(fg==IntPtr.Zero||!IsWindow(fg)||!IsWindowVisible(fg)||!IsWindowEnabled(fg)
            ||GetWindow(fg,4)!=IntPtr.Zero||GetLastActivePopup(fg)!=fg||Cloaked(fg))return "";
        uint pid=Pid(fg);
        string path=ProcessPath(pid), cls=Class(fg);
        if(!Explorer(fg)&&BrowserPublisher(cls,path).Length==0)return "";
        if(!NormalToken(pid))return "";
        var windowMonitor=new MonitorInfo{size=(uint)Marshal.SizeOf(typeof(MonitorInfo))};
        IntPtr monitor=MonitorFromWindow(fg,0);
        if(monitor==IntPtr.Zero||!GetMonitorInfo(monitor,ref windowMonitor)
            ||!String.Equals(screen,windowMonitor.device,StringComparison.Ordinal))return "";
        long started=Started(pid);
        return started==0?"":RecordId(new Record{handle=fg,pid=pid,started=started});
    }
    static bool SameBackTarget(IntPtr fg,string screen,string token) {
        return !String.IsNullOrEmpty(token)&&GetForegroundWindow()==fg&&DefaultInputDesktop()&&
            String.Equals(token,BackToken(fg,screen),StringComparison.Ordinal);
    }
    static int Back(string screen,string token) {
        IntPtr fg=GetForegroundWindow();
        if(!SameBackTarget(fg,screen,token))return Emit("unavailable","back-target-changed-or-unsupported");
        if(!Explorer(fg)){
            var path=ProcessPath(Pid(fg));
            var publisher=BrowserPublisher(Class(fg),path);
            if(publisher.Length==0||!SafePath(path))return Emit("blocked","browser-path-unverified");
            using(var file=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.Read))
                if(!PublisherTrust(path,file.SafeFileHandle.DangerousGetHandle(),publisher))return Emit("blocked","browser-signer-unverified");
            if(!SameBackTarget(fg,screen,token))return Emit("blocked","window-changed");
            IntPtr handled;
            IntPtr sent=SendMessageTimeout(fg,0x0319,fg,new IntPtr(1<<16),0x0003,150,out handled);
            return sent!=IntPtr.Zero&&handled!=IntPtr.Zero?Emit("ok","browser-back-requested"):Emit("unavailable","browser-back-unhandled");
        }
        object raw=Activator.CreateInstance(Type.GetTypeFromProgID("Shell.Application",true)),windows=null,chosen=null;
        try {
            dynamic shell=raw;windows=shell.Windows();dynamic all=windows;int count=all.Count;
            for(int i=0;i<count;i++) {
                object cand=all.Item(i);
                if(cand==null)continue;
                bool retained=false;
                try {
                    dynamic w=cand;
                    // IWebBrowser2.HWND is a LONG_PTR. Convert both COM widths without truncation.
                    if(Convert.ToInt64(w.HWND)!=fg.ToInt64())continue;
                    if(chosen!=null)return Emit("unavailable","explorer-window-ambiguous");
                    chosen=cand;retained=true;
                }catch(COMException){}finally{if(!retained)Release(cand);}
            }
            if(chosen==null)return Emit("unavailable","explorer-adapter-unavailable");
            if(!SameBackTarget(fg,screen,token))return Emit("blocked","window-changed");
            dynamic entry=chosen;
            string file=Convert.ToString(entry.FullName);
            if(!ExeEquals(file,Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows),"explorer.exe")))
                return Emit("unavailable","explorer-adapter-unverified");
            try {entry.GoBack();return Emit("ok","explorer-back-requested");}
            catch(COMException){return Emit("unavailable","explorer-back-unavailable");}
        } finally {Release(chosen);Release(windows);Release(raw);}
    }
    static bool SafePath(string path) {
        for(string x=path;!String.IsNullOrEmpty(x);x=Path.GetDirectoryName(x)){
            if((File.GetAttributes(x)&FileAttributes.ReparsePoint)!=0)return false;
            if(Path.GetPathRoot(x)==x)return true;
        }
        return false;
    }
    static bool PublisherTrust(string path,IntPtr openHandle,string publisher) {
        Guid policy=new Guid("00AAC56B-CD44-11D0-8CC2-00C04FC295EE");
        IntPtr fileMem=Marshal.AllocHGlobal(Marshal.SizeOf(typeof(TrustFile)));
        IntPtr pathMem=Marshal.StringToHGlobalUni(path);
        var data=new TrustData {size=(uint)Marshal.SizeOf(typeof(TrustData)), ui=2,revocation=0,choice=1,
            file=fileMem,stateAction=1,flags=0x1000};
        try {
            var f=new TrustFile{size=(uint)Marshal.SizeOf(typeof(TrustFile)),path=pathMem,file=openHandle};
            Marshal.StructureToPtr(f,fileMem,false);
            if(WinVerifyTrust(new IntPtr(-1),ref policy,ref data)!=0)return false;
            IntPtr provider=WTHelperProvDataFromStateData(data.state);
            if(provider==IntPtr.Zero)return false;
            IntPtr signer=WTHelperGetProvSignerFromChain(provider,0,false,0);
            if(signer==IntPtr.Zero)return false;
            IntPtr verified=WTHelperGetProvCertFromChain(signer,0);
            if(verified==IntPtr.Zero)return false;
            // CRYPT_PROVIDER_CERT begins with DWORD cbStruct followed by PCCERT_CONTEXT.
            if(Marshal.ReadInt32(verified)<16)return false;
            IntPtr context=Marshal.ReadIntPtr(verified,8);
            if(context==IntPtr.Zero)return false;
            using(var cert=new X509Certificate2(context)) {
                return cert.GetNameInfo(X509NameType.SimpleName,false)==publisher
                    && Regex.IsMatch(cert.Subject,@"(?:^|,\s*)O="+Regex.Escape(publisher)+@"(?:,|$)",RegexOptions.CultureInvariant);
            }
        } finally{
            if(data.state!=IntPtr.Zero){data.stateAction=2;WinVerifyTrust(new IntPtr(-1),ref policy,ref data);}
            Marshal.FreeHGlobal(pathMem);Marshal.FreeHGlobal(fileMem);
        }
    }
    [ComImport, Guid("2e941141-7f97-4756-ba1d-9decde894a3d"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IApplicationActivationManager {
        [PreserveSig] int ActivateApplication([MarshalAs(UnmanagedType.LPWStr)] string appUserModelId,
            [MarshalAs(UnmanagedType.LPWStr)] string arguments, uint options, out uint pid);
    }
    static int ClickToDo() {
        if(!DefaultInputDesktop())return Emit("blocked","desktop-changed");
        var clsid=new Guid("45ba127d-10a8-46ea-8ab7-56ea9078943c");
        var raw=Activator.CreateInstance(Type.GetTypeFromCLSID(clsid,true));
        try {
            uint pid;
            int result=((IApplicationActivationManager)raw).ActivateApplication(
                "MicrosoftWindows.Client.CoreAI_cw5n1h2txyewy!ClickToDoApp","",0,out pid);
            return result>=0 && pid!=0?Emit("ok","click-to-do-requested"):Emit("unavailable","click-to-do-unavailable");
        } finally {Release(raw);}
    }
    static bool FixtureSupported(string action){return Actions.Contains(action);}
    static string Route(string action,bool state,bool fullscreen) {
        if(action=="state")return "state";
        if(!Actions.Contains(action))return "invalid";
        return !state?"unavailable":fullscreen?"fullscreen":action;
    }
    static void Check(bool yes,string tag){if(!yes)throw new InvalidOperationException(tag);}
    static int Test(){
        Check(Marshal.SizeOf(typeof(Input))==40&&Marshal.SizeOf(typeof(TrustFile))==32&&Marshal.SizeOf(typeof(TrustData))==88,"abi");
        foreach(string a in Actions)Check(FixtureSupported(a)&&Route(a,true,false)==a,"route");
        Check(Route("cmd",true,false)=="invalid"&&Route("back",false,false)=="unavailable"&&Route("tasks",true,true)=="fullscreen","gating");
        var rows=new List<Record>{new Record{handle=(IntPtr)8,pid=3,started=5},new Record{handle=(IntPtr)2,pid=10,started=1},new Record{handle=(IntPtr)7,pid=8,started=5}};
        Check(Select(rows,(IntPtr)8,false).handle==(IntPtr)7&&Select(rows,(IntPtr)8,true).handle==(IntPtr)2,"order");
        Check(Select(rows,(IntPtr)7,false).handle==(IntPtr)2&&Select(rows,IntPtr.Zero,true).handle==(IntPtr)7,"wrap");
        Check(Select(new List<Record>{rows[0]},rows[0].handle,false).handle==IntPtr.Zero,"single");
        int called=0;
        Check(Activate(()=>false,()=>{called++;return true;},()=>true)=="window-changed"&&called==0,"closed");
        Check(Activate(()=>true,()=>false,()=>{called++;return true;})=="foreground-denied"&&called==0,"denial");
        Check(Activate(()=>true,()=>true,()=>false)=="foreground-not-confirmed","not-confirmed");
        Check(Activate(()=>true,()=>true,()=>true)=="window-activated","activated");
        var frame=new Rect{left=-2000,right=0,bottom=1200};var work=new Rect{left=-2000,right=0,bottom=1140};
        Check(frame.Contains(work)&&frame.Covers(frame)&&!work.Covers(frame),"geometry");
        Input[] desktop=BuildChord(new ushort[]{91,68});
        Check(desktop[0].key.key==91&&desktop[1].key.key==68&&desktop[2].key.key==68&&desktop[2].key.flags==2&&desktop[3].key.key==91,"win-d-order");
        Input[] chord=BuildChord(new ushort[]{18,16,9});
        Check(chord[0].key.key==18&&chord[1].key.key==16&&chord[2].key.key==9&&chord[3].key.flags==2,"shortcut-order");
        Check(ReleaseTail(chord,1).Length==1&&ReleaseTail(chord,1)[0].key.key==18
            &&ReleaseTail(chord,2).Length==2&&ReleaseTail(chord,5)[0].key.key==18
            &&ReleaseTail(chord,0).Length==0&&ReleaseTail(chord,6).Length==0,"shortcut-release");
        var seq=new List<Record>{new Record{handle=(IntPtr)8,pid=3,started=5},new Record{handle=(IntPtr)2,pid=10,started=1},new Record{handle=(IntPtr)7,pid=8,started=5}};
        long now=DateTime.UtcNow.Ticks;
        string token=SequenceToken(seq,(IntPtr)2,now);
        var reordered = new List<Record>{seq[1],seq[2],seq[0]};
        ReuseSequence(reordered,(IntPtr)2,token,now);
        Check(reordered[0].handle==seq[0].handle&&Adjacent(reordered,(IntPtr)2,true).handle==seq[2].handle
            &&Adjacent(reordered,(IntPtr)2,false).handle==seq[0].handle,"bidirectional-cycle");
        var stale = new List<Record>{seq[1],seq[2],seq[0]};
        ReuseSequence(stale,(IntPtr)2,token,now+TimeSpan.FromSeconds(7).Ticks);
        Check(stale[0].handle==seq[1].handle,"timeout-refresh");
        var replaced=new List<Record>{new Record{handle=(IntPtr)2,pid=11,started=9},seq[2],seq[0]};
        ReuseSequence(replaced,(IntPtr)2,token,now);
        Check(replaced[0].pid==11&&replaced[1].handle==seq[2].handle,"identity-change");
        var fixedRoots=new[]{@"C:\Program Files",@"C:\Program Files (x86)"};
        Check(BrowserPublisher("Chrome_WidgetWin_1",@"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",fixedRoots)=="Microsoft Corporation","browser-edge");
        Check(BrowserPublisher("Chrome_WidgetWin_1",@"C:\Program Files\Google\Chrome\Application\chrome.exe",fixedRoots)=="Google LLC","browser-chrome");
        Check(BrowserPublisher("MozillaWindowClass",@"C:\Program Files\Mozilla Firefox\firefox.exe",fixedRoots)=="Mozilla Corporation","browser-firefox");
        Check(BrowserPublisher("#32770",@"C:\Program Files\Google\Chrome\Application\chrome.exe",fixedRoots)==""&&BrowserPublisher("Chrome_WidgetWin_1",@"C:\Temp\chrome.exe",fixedRoots)=="","browser-denial");
        return Emit("ok","mock-tests-passed");
    }
    [STAThread] static int Main(string[] args) {
        try{
            if(args.Length<1||args.Length>2 || (args.Length==2 && args[0]!="previous" && args[0]!="next" && args[0]!="back"))return Emit("error","invalid-arguments");
            string a=args[0];
            if(a=="self-test")return Test();
            if(!Actions.Contains(a))return Emit("error","invalid-action");
            SetThreadDpiAwarenessContext(new IntPtr(-4)); // per-monitor-v2, this process/thread only
            if(a=="state")return State();
            string scr,reason;MonitorInfo info;bool full;
            bool usable=TryState(out scr,out info,out full,out reason);
            switch(Route(a,usable,full)){
                case "unavailable":return Emit("unavailable",reason);
                case "fullscreen":return Emit("blocked","internal-display-fullscreen");
                case "desktop":return Desktop();
                case "tasks":return Tasks();
                case "previous":return Switch(true,args.Length==2?args[1]:null);
                case "next":return Switch(false,args.Length==2?args[1]:null);
                case "back":return Back(scr,args.Length==2?args[1]:null);
                case "click-to-do":return ClickToDo();
                default:return Emit("error","invalid-action");
            }
        }catch(UnauthorizedAccessException){return Emit("blocked","access-denied");}
        catch(COMException){return Emit("unavailable","system-adapter-unavailable");}
        catch(Exception){return Emit("error","native-failure");}
    }
}

