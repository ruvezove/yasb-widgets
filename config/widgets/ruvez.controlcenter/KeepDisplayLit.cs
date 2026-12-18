using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using Microsoft.Win32.SafeHandles;

internal static class KeepDisplayLit {
    const uint Continuous = 0x80000000;
    const uint DisplayRequired = 0x00000002;
    const uint SnapProcess = 0x00000002;
    static readonly IntPtr Invalid = new IntPtr(-1);
    static readonly Regex TokenPattern = new Regex(@"\A[a-z0-9]{20,64}\z", RegexOptions.CultureInvariant);
    static EventWaitHandle consoleStop, releaseAck;
    static readonly CtrlHandler Handler = OnConsoleControl;

    [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
    struct ProcessEntry32 {
        public uint size, usage, pid;
        public UIntPtr defaultHeap;
        public uint module, threads, parent;
        public int priority;
        public uint flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst=260)] public string file;
    }
    delegate bool CtrlHandler(uint type);
    [DllImport("kernel32.dll", ExactSpelling=true)] static extern uint SetThreadExecutionState(uint flags);
    [DllImport("kernel32.dll", ExactSpelling=true, SetLastError=true)] static extern IntPtr CreateToolhelp32Snapshot(uint flags,uint pid);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, ExactSpelling=true, SetLastError=true)]
    static extern bool Process32FirstW(IntPtr snapshot,ref ProcessEntry32 entry);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, ExactSpelling=true, SetLastError=true)]
    static extern bool Process32NextW(IntPtr snapshot,ref ProcessEntry32 entry);
    [DllImport("kernel32.dll", ExactSpelling=true, SetLastError=true)] static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll", ExactSpelling=true, SetLastError=true)]
    static extern bool SetConsoleCtrlHandler(CtrlHandler callback,bool add);

    sealed class OwnerWait : WaitHandle {
        public OwnerWait(IntPtr handle) { SafeWaitHandle = new SafeWaitHandle(handle,false); }
    }

    static bool OnConsoleControl(uint type) {
        // Handler thread signals; only Main sets and clears the execution-state flags.
        EventWaitHandle stop=consoleStop, ack=releaseAck;
        if(stop==null||ack==null)return false;
        try { stop.Set(); ack.WaitOne(800); return true; }
        catch(ObjectDisposedException) { return false; }
    }

    static uint ParentId(int pid) {
        IntPtr snap=CreateToolhelp32Snapshot(SnapProcess,0);
        if(snap==Invalid)return 0;
        try {
            var item=new ProcessEntry32 {size=(uint)Marshal.SizeOf(typeof(ProcessEntry32))};
            if(!Process32FirstW(snap,ref item))return 0;
            do { if(item.pid==(uint)pid)return item.parent; }
            while(Process32NextW(snap,ref item));
            return 0;
        } finally { CloseHandle(snap); }
    }

    static Process GetOwner() {
        Process owner=null;
        try {
            using(var self=Process.GetCurrentProcess()) {
                uint parent=ParentId(self.Id);
                if(parent==0 || parent>Int32.MaxValue || parent==self.Id)return null;
                owner=Process.GetProcessById((int)parent);
                // Open the process handle before checking identity and retain it for the whole session.
                var held=owner.Handle;
                string expected=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),"YASB","yasb.exe");
                if(!owner.HasExited && owner.SessionId==self.SessionId &&
                    owner.StartTime.ToUniversalTime()<=self.StartTime.ToUniversalTime() &&
                    String.Equals(Path.GetFullPath(owner.MainModule.FileName),expected,StringComparison.OrdinalIgnoreCase)) {
                    var accepted=owner;
                    owner=null;
                    return accepted;
                }
            }
        } catch { /* An unverifiable owner is never accepted. */ }
        finally { if(owner!=null)owner.Dispose(); }
        return null;
    }

    static string CurrentName(string token,out SecurityIdentifier user) {
        using(var identity=WindowsIdentity.GetCurrent())user=identity.User;
        if(user==null)throw new InvalidOperationException();
        return @"Local\YASB.DisplayHold." + user.Value + "." + token;
    }

    static void Emit(string status,long deadline,string reason) {
        // Strings are fixed internal ASCII tags, never exception text, token, path or user SID.
        Console.Out.WriteLine("{\"status\":\""+status+"\",\"deadlineMs\":"+
            deadline.ToString(CultureInfo.InvariantCulture)+",\"reason\":\""+reason+"\"}");
        Console.Out.Flush();
    }
    static int Error(string reason) { Emit("error",0,reason); return 1; }

    static string WaitReason(WaitHandle[] handles,int waitMs) {
        int index=WaitHandle.WaitAny(handles,waitMs);
        if(index==0)return "owner-exit";
        if(index==1)return "requested";
        if(index==2)return "console-stop";
        return "expired";
    }

    static string WaitUntil(WaitHandle[] handles, DateTime deadlineUtc, int intervalMs) {
        if(intervalMs==Timeout.Infinite)return WaitReason(handles,Timeout.Infinite);
        var elapsed=Stopwatch.StartNew();
        while(true) {
            // Some Windows waits exclude system-suspend time. Reconcile against UTC after
            // resume, and use the monotonic elapsed time as a bound if wall time rolls back.
            double remaining=Math.Min(intervalMs-elapsed.Elapsed.TotalMilliseconds,
                (deadlineUtc-DateTime.UtcNow).TotalMilliseconds);
            if(remaining<=0)return "expired";
            string result=WaitReason(handles,(int)Math.Min(750,Math.Ceiling(remaining)));
            if(result!="expired")return result;
        }
    }
    static int RunSession(Func<uint,uint> apply,Func<string> wait,Action<string,long,string> send,long deadline) {
        bool acquired=false;
        bool released=false;
        string outcome="session-runtime-error";
        try {
            acquired=apply(Continuous|DisplayRequired)!=0;
            if(acquired) {
                send("active",deadline,"display-only");
                outcome=wait();
            } else outcome="execution-state-rejected";
        } catch { outcome="session-runtime-error"; }
        finally {
            if(acquired) {
                try { released=apply(Continuous)!=0; }
                catch { released=false; }
            }
        }
        if(acquired && !released)outcome="execution-state-clear-failed";
        bool ok=acquired && released && outcome!="session-runtime-error";
        send(ok ? "stopped":"error",0,outcome);
        return ok ? 0:1;
    }

    static int Session(int minutes,string token) {
        using(var owner=GetOwner()) {
            if(owner==null)return Error("owner-unverified");
            using(var parentWait=new OwnerWait(owner.Handle))
            using(var signal=new EventWaitHandle(false,EventResetMode.ManualReset))
            using(var done=new EventWaitHandle(false,EventResetMode.ManualReset)) {
                if(parentWait.WaitOne(0))return Error("owner-exit-before-start");
                SecurityIdentifier sid;
                string name=CurrentName(token,out sid);
                var acl=new EventWaitHandleSecurity();
                acl.SetAccessRuleProtection(true,false);
                acl.SetOwner(sid);
                acl.AddAccessRule(new EventWaitHandleAccessRule(sid,EventWaitHandleRights.FullControl,AccessControlType.Allow));
                bool created;
                using(var cancelled=new EventWaitHandle(false,EventResetMode.ManualReset,name,out created,acl)) {
                    if(!created)return Error("session-name-already-in-use");
                    var handles=new WaitHandle[]{parentWait,cancelled,signal};
                    if(parentWait.WaitOne(0))return Error("owner-exit-before-start");
                    if(cancelled.WaitOne(0)){Emit("stopped",0,"requested-before-start");return 0;}
                    consoleStop=signal;
                    releaseAck=done;
                    bool handler=SetConsoleCtrlHandler(Handler,true);
                    try {
                        DateTime epoch=new DateTime(1970,1,1,0,0,0,DateTimeKind.Utc);
                        DateTime deadlineUtc=minutes==0 ? DateTime.MaxValue : DateTime.UtcNow.AddMinutes(minutes);
                        long deadline=minutes==0 ? 0 : (long)(deadlineUtc-epoch).TotalMilliseconds;
                        int waitMs=minutes==0 ? Timeout.Infinite : minutes*60000;
                        return RunSession(SetThreadExecutionState,()=>WaitUntil(handles,deadlineUtc,waitMs),Emit,deadline);
                    } finally {
                        done.Set();
                        if(handler)SetConsoleCtrlHandler(Handler,false);
                        consoleStop=null;
                        releaseAck=null;
                    }
                }
            }
        }
    }

    static int Stop(string token) {
        try {
            SecurityIdentifier user;
            string name=CurrentName(token,out user);
            using(var session=EventWaitHandle.OpenExisting(name,EventWaitHandleRights.Modify)) {
                if(!session.Set())return Error("stop-signal-failed");
            }
            Emit("stopped",0,"stop-requested");
            return 0;
        } catch(WaitHandleCannotBeOpenedException) {
            Emit("stopped",0,"session-not-running");
            return 0;
        } catch(UnauthorizedAccessException) { return Error("stop-access-denied"); }
    }

    static int Main(string[] args) {
        Console.OutputEncoding=new UTF8Encoding(false);
        try {
            if(args.Length==1 && args[0]=="self-test")return SelfTest();
            if(args.Length==2 && args[0]=="stop" && TokenPattern.IsMatch(args[1]))return Stop(args[1]);
            if(args.Length==3 && args[0]=="session" && TokenPattern.IsMatch(args[2])) {
                int minutes;
                if((args[1]!="0" && args[1]!="15" && args[1]!="30" && args[1]!="60") ||
                    !Int32.TryParse(args[1],NumberStyles.None,CultureInfo.InvariantCulture,out minutes))
                    return Error("invalid-duration");
                return Session(minutes,args[2]);
            }
            return Error("invalid-command-or-token");
        } catch(UnauthorizedAccessException) { return Error("session-access-denied"); }
        catch { return Error("session-initialization-error"); }
    }

    static int SelfTest() {
        string[] outcomes={"owner-exit","requested","expired","console-stop"};
        foreach(string expected in outcomes) {
            int steps=0, lines=0;
            string status="", reason="";
            int rc=RunSession(flags=>{
                ++steps;
                uint required=steps==1 ? Continuous|DisplayRequired : Continuous;
                if(flags!=required)throw new InvalidOperationException();
                return required;
            },()=>expected,(state,d,why)=>{++lines;status=state;reason=why;},5000);
            if(steps!=2||lines!=2||rc!=0||status!="stopped"||reason!=expected)return Error("self-test-lifecycle-failed");
        }
        using(var owner=new EventWaitHandle(false,EventResetMode.ManualReset))
        using(var stopped=new EventWaitHandle(false,EventResetMode.ManualReset))
        using(var interrupted=new EventWaitHandle(false,EventResetMode.ManualReset)) {
            var mock=new WaitHandle[]{owner,stopped,interrupted};
            if(WaitReason(mock,0)!="expired" || WaitUntil(mock,DateTime.UtcNow.AddSeconds(-1),100000)!="expired")return Error("self-test-expiry-failed");
            stopped.Set();
            if(WaitReason(mock,0)!="requested")return Error("self-test-stop-failed");
            owner.Set();
            if(WaitReason(mock,0)!="owner-exit")return Error("self-test-owner-failed");
        }
        int clears=0;
        int error=RunSession(flags=>{if(flags==Continuous)clears++;return Continuous;},
            ()=>{throw new InvalidOperationException();},(status,d,reason)=>{},0);
        if(error==0||clears!=1)return Error("self-test-cleanup-failed");
        Emit("stopped",0,"self-test-passed");
        return 0;
    }
}
