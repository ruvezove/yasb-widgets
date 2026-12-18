using System;
using System.Runtime.InteropServices;
using System.Text;
using System.IO;
using System.Diagnostics;
using System.Threading;

class Rating {
    delegate bool Visit(IntPtr h, IntPtr data);
    [DllImport("user32.dll")] static extern bool EnumWindows(Visit cb, IntPtr data);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h,out int pid);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,StringBuilder name,int len);
    [DllImport("user32.dll")] static extern int GetWindowTextLengthW(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll")] static extern uint SendInput(uint count,Input[] inputs,int size);
    [StructLayout(LayoutKind.Sequential)] struct Input {
        public uint type;
        public Payload data;
    }
    [StructLayout(LayoutKind.Explicit)] struct Payload {
        [FieldOffset(0)] public Keyboard key;
        [FieldOffset(0)] public Mouse pad;
    }
    [StructLayout(LayoutKind.Sequential)] struct Mouse {
        public int x,y;
        public uint data,flags,time;
        public UIntPtr extra;
    }
    [StructLayout(LayoutKind.Sequential)] struct Keyboard {
        public ushort vk,scan;
        public uint flags,time;
        public UIntPtr extra;
    }
    static Input Key(ushort scan,bool up) {
        return new Input {type=1,data=new Payload {key=new Keyboard {scan=scan,flags=up?10u:8u}}};
    }
    static readonly string exe = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        @"Programs\YandexMusic\Яндекс Музыка.exe");
    static bool IsPlayer(IntPtr hwnd) {
        var cls=new StringBuilder(128);
        GetClassName(hwnd,cls,128);
        if (cls.ToString()!="Chrome_WidgetWin_1" || GetWindowTextLengthW(hwnd)==0) return false;
        int pid;
        GetWindowThreadProcessId(hwnd,out pid);
        try {
            using(var p=Process.GetProcessById(pid))
                return string.Equals(p.MainModule.FileName,exe,StringComparison.OrdinalIgnoreCase);
        } catch { return false; }
    }
    static int Error(string text) { Console.WriteLine(text); return 1; }
    static int Main(string[] args) {
        if (args.Length!=1 || (args[0]!="Like" && args[0]!="Dislike" && args[0]!="Check")) return 2;
        IntPtr target=IntPtr.Zero;
        int count=0;
        EnumWindows((h,unused)=>{
            if (IsPlayer(h)) { target=h; count++; }
            return true;
        },IntPtr.Zero);
        if (count!=1) return Error("Open the main Yandex Music window.");
        if (!IsWindowVisible(target) || IsIconic(target)) return Error("Open Yandex Music first.");
        if (args[0]=="Check") { Console.WriteLine("Ready");return 0; }
        IntPtr previous=GetForegroundWindow();
        try {
            for(int i=0;i<15 && GetForegroundWindow()!=target;i++) {
                SetForegroundWindow(target);
                Thread.Sleep(30);
            }
            Thread.Sleep(90);
            foreach(int k in new int[]{16,17,18,91,92,68,70})
                if(GetAsyncKeyState(k)<0) return Error("Release the shortcut keys and try again.");
            if (!IsPlayer(target) || !IsWindowVisible(target) || IsIconic(target) || GetForegroundWindow()!=target)
                return Error("Bring Yandex Music to the front.");
            ushort scan=(ushort)(args[0]=="Like"?33:32);
            if(SendInput(2,new[]{Key(scan,false),Key(scan,true)},Marshal.SizeOf(typeof(Input)))!=2)
                return Error("Windows blocked the shortcut.");
            Thread.Sleep(180);
            Console.WriteLine(args[0]+" shortcut sent");
            return 0;
        } finally {
            if (GetForegroundWindow()==target && previous!=target) {
                if (previous!=IntPtr.Zero) SetForegroundWindow(previous);
            }
        }
    }
}
