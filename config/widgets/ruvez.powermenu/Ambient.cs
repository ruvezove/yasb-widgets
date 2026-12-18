using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;

static class Ambient {
    const uint KeepDisplayOn = 0x80000003;
    const uint ResetExecutionState = 0x80000000;

    [StructLayout(LayoutKind.Sequential)]
    struct PowerStatus {
        public byte ACLineStatus, BatteryFlag, BatteryPercent, SystemStatusFlag;
        public uint BatteryLifeTime, BatteryFullLifeTime;
    }

    [DllImport("kernel32.dll")]
    static extern uint SetThreadExecutionState(uint flags);
    [DllImport("kernel32.dll")]
    static extern bool GetSystemPowerStatus(out PowerStatus status);

    static readonly string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "YASB");

    static string Read(string file, int seconds) {
        try {
            string path = Path.Combine(folder, file);
            if ((DateTime.UtcNow - File.GetLastWriteTimeUtc(path)).TotalSeconds < seconds)
                return File.ReadAllText(path).Trim();
        } catch (IOException) { }
        catch (UnauthorizedAccessException) { }
        return "";
    }

    static string BatterySummary() {
        PowerStatus status;
        string pc = GetSystemPowerStatus(out status) && status.BatteryPercent <= 100
            ? "PC  " + status.BatteryPercent + "%" : "";
        string phone = Read("phone-level.txt", 45);
        string mobile = phone == "online" ? "Phone online" : phone != "" && phone != "-1" ? "Phone  " + phone + "%" : "";
        return pc + (pc != "" && mobile != "" ? "     " : "") + mobile;
    }

    static int Main(string[] args) {
        if (args.Length != 1 || args[0] != "session") return 2;
        Console.OutputEncoding = new UTF8Encoding(false);
        if (SetThreadExecutionState(KeepDisplayOn) == 0) return 1;
        try {
            var json = new JavaScriptSerializer();
            string previousWeather = null, previousBattery = null;
            for (;;) {
                string weather = Read("weather-now.txt", 7200);
                string batterySummary = BatterySummary();
                if (weather != previousWeather || batterySummary != previousBattery) {
                    Console.WriteLine(json.Serialize(new { weather, batterySummary }));
                    previousWeather = weather;
                    previousBattery = batterySummary;
                }
                Thread.Sleep(5000);
            }
        } finally {
            SetThreadExecutionState(ResetExecutionState);
        }
    }
}
