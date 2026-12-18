using System;
using System.Diagnostics;
using System.Management;
using System.Threading.Tasks;

static class WatchDevice {
    static void Report(EventArrivedEventArgs change, string kind) {
        using (change.NewEvent) Console.WriteLine(kind);
    }

    // Hold a process handle through Exited registration; a recycled PID cannot keep this watcher alive.
    static Process Owner() {
        using (var self = Process.GetCurrentProcess())
        using (var entry = new ManagementObject("Win32_Process.Handle='" + self.Id + "'")) {
            entry.Get();
            int ownerId = Convert.ToInt32(entry["ParentProcessId"]);
            Process owner;
            try { owner = Process.GetProcessById(ownerId); }
            catch (ArgumentException) { return null; }
            try {
                if (!owner.HasExited && owner.StartTime <= self.StartTime)
                    return owner;
            } catch (InvalidOperationException) {
                // The owner closed during lookup.
            } catch {
                owner.Dispose();
                throw;
            }
            owner.Dispose();
            return null;
        }
    }

    static int Main() {
        const string query = "SELECT * FROM {0} WHERE EventType=2 OR EventType=3";
        var stopped = new TaskCompletionSource<bool>();
        try {
            using (var owner = Owner()) {
                if (owner == null) return 0;
                EventHandler ownerExited = (sender, change) => stopped.TrySetResult(true);
                owner.Exited += ownerExited;
                try {
                    owner.EnableRaisingEvents = true;
                    if (owner.HasExited) return 0;
                    using (var devices = new ManagementEventWatcher(String.Format(query, "Win32_DeviceChangeEvent")))
                    using (var volumes = new ManagementEventWatcher(String.Format(query, "Win32_VolumeChangeEvent"))) {
                        devices.EventArrived += (sender, change) => Report(change, "devices");
                        volumes.EventArrived += (sender, change) => Report(change, "volumes");
                        StoppedEventHandler stop = (sender, status) => stopped.TrySetResult(true);
                        devices.Stopped += stop;
                        volumes.Stopped += stop;
                        try {
                            devices.Start();
                            volumes.Start();
                            stopped.Task.Wait();
                            return 0;
                        } finally {
                            devices.Stopped -= stop;
                            volumes.Stopped -= stop;
                        }
                    }
                } finally {
                    owner.Exited -= ownerExited;
                }
            }
        } catch (ManagementException error) {
            Console.Error.WriteLine(error.Message);
            return 1;
        } catch (System.ComponentModel.Win32Exception error) {
            Console.Error.WriteLine(error.Message);
            return 1;
        }
    }
}
