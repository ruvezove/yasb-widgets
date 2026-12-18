using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;

public sealed class ModifierTap {
    [DllImport("user32.dll")]
    static extern short GetAsyncKeyState(int key);
    static bool Down(int key) { return GetAsyncKeyState(key) < 0; }

    static int Modifiers() {
        return (Down(17) ? 1 : 0) | (Down(18) ? 2 : 0) | (Down(16) ? 4 : 0) | (Down(91) || Down(92) ? 8 : 0);
    }

    static bool OtherDown() {
        for (int key = 1; key < 255; key++) {
            if ((key >= 16 && key <= 18) || key == 91 || key == 92 || (key >= 160 && key <= 165)) continue;
            if (Down(key)) return true;
        }
        return false;
    }

    bool armed;
    bool blocked = true;
    readonly int target;
    public ModifierTap(int mask) { target = mask; }

    public bool Observe(int held, bool other) {
        if (held == 0) {
            bool fire = armed && !blocked && !other;
            armed = blocked = false;
            return fire;
        }
        if (other || (held & ~target) != 0) blocked = true;
        if (held == target && !blocked) armed = true;
        return false;
    }

    static int Main(string[] args) {
        if (args.Length != 1) return 1;
        int mask = 0;
        foreach (string part in args[0].Split('+')) {
            switch (part) {
                case "ctrl": mask |= 1; break;
                case "alt": mask |= 2; break;
                case "shift": mask |= 4; break;
                case "win": mask |= 8; break;
                default: return 1;
            }
        }
        var tap = new ModifierTap(mask);
        var time = Stopwatch.StartNew();
        while (time.ElapsedMilliseconds < 300000) {
            int held = Modifiers();
            bool conflict = (held == mask || tap.armed) && (OtherDown() || (mask == 3 && Down(165) && !Down(164)));
            if (tap.Observe(held, conflict)) {
                Console.WriteLine("tap");
                return 0;
            }
            Thread.Sleep(held != 0 ? 8 : 20);
        }
        return 0;
    }
}
