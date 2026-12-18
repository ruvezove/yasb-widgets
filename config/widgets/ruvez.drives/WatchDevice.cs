using System;
using System.Management;

class WatchDevice {
    static int Main(string[] args) {
        if (args.Length != 1 || (args[0] != "volumes" && args[0] != "devices")) return 2;
        string source = args[0] == "volumes" ? "Win32_VolumeChangeEvent" : "Win32_DeviceChangeEvent";
        using (var listener = new ManagementEventWatcher("SELECT * FROM " + source + " WHERE EventType=2 OR EventType=3")) {
            listener.Options.Timeout = TimeSpan.FromMinutes(5);
            try {
                using (var change = listener.WaitForNextEvent())
                    Console.WriteLine(change["EventType"]);
            } catch (ManagementException error) {
                if (error.ErrorCode != ManagementStatus.Timedout) return 1;
            }
        }
        return 0;
    }
}
