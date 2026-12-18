using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Diagnostics;
using System.IO;
using System.Net.NetworkInformation;
using System.Security.Cryptography;
using System.Threading;
using Windows.Networking.Connectivity;

public static class ControlCenterWindows
{
    [DllImport("user32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern bool SystemParametersInfo(uint action, uint parameter, out int value, uint flags);
    const uint ReadClientAnimations = 0x1042;

    [ComImport]
    [Guid("2e941141-7f97-4756-ba1d-9decde894a3d")]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IApplicationActivationManager
    {
        [PreserveSig] int ActivateApplication([MarshalAs(UnmanagedType.LPWStr)] string appUserModelId,
            [MarshalAs(UnmanagedType.LPWStr)] string arguments, uint options, out uint processId);
    }
    static readonly Guid ActivationManager=new Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C");

    [STAThread]
    public static int Main(string[] arguments)
    {
        Console.OutputEncoding=new UTF8Encoding(false);
        if (arguments.Length > 0 && arguments[0] == "network-cost") {
            try { return NetworkCost(arguments); }
            catch (Exception) { return NetworkResult("unavailable"); }
        }
        if (arguments.Length!=1) return Failure();
        if (arguments[0]=="motion") {
            int enabled;
            bool success=SystemParametersInfo(ReadClientAnimations,0,out enabled,0);
            Console.WriteLine(success ? (enabled!=0 ? "{\"status\":\"ok\",\"animationsEnabled\":true}" :
                "{\"status\":\"ok\",\"animationsEnabled\":false}") : "{\"status\":\"unavailable\",\"animationsEnabled\":false}");
            return success?0:1;
        }
        if(arguments[0]!="snipping") return Failure();
        IApplicationActivationManager activator=null;
        try {
            activator=(IApplicationActivationManager)Activator.CreateInstance(Type.GetTypeFromCLSID(ActivationManager,true));
            uint pid;
            int hresult=activator.ActivateApplication("Microsoft.ScreenSketch_8wekyb3d8bbwe!App",null,0,out pid);
            if(hresult<0) return Failure();
            Console.WriteLine("{\"status\":\"opened\"}");
            return 0;
        } catch(COMException) { return Failure(); }
        catch(InvalidCastException) { return Failure(); }
        finally { if(activator!=null) Marshal.ReleaseComObject(activator); }
    }
    // A per-profile change, not a registry edit. Recheck the connection before writing
    // so a click on an old tile cannot mark a newly connected network as metered.
    static int NetworkCost(string[] arguments)
    {
        if (arguments.Length < 2 || (arguments[1] != "read" && arguments[1] != "metered" &&
                arguments[1] != "unmetered")) return Failure();
        bool change = arguments[1] != "read";
        if (arguments.Length != (change ? 3 : 2)) return Failure();
        var connection = NetworkInformation.GetInternetConnectionProfile();
        if (connection == null || !connection.IsWlanConnectionProfile || connection.NetworkAdapter == null)
            return NetworkResult("not-wifi");
        string name = connection.ProfileName;
        Guid adapter = connection.NetworkAdapter.NetworkAdapterId;
        string token;
        using (var hash = SHA256.Create()) {
            token = BitConverter.ToString(hash.ComputeHash(Encoding.UTF8.GetBytes(adapter.ToString("D") + "|" + name))).Replace("-", "");
        }
        string[] unavailable = { "\"", "\r", "\n", "\0", "\\" };
        if (String.IsNullOrWhiteSpace(name) || Array.Exists(unavailable, part => name.Contains(part)))
            return NetworkResult("unavailable");
        bool requestedMetered = arguments[1] == "metered";
        if (change) {
            if (!String.Equals(token, arguments[2], StringComparison.Ordinal))
                return NetworkResult("changed");
            string alias = null;
            foreach (var item in NetworkInterface.GetAllNetworkInterfaces()) {
                Guid id;
                if (item.NetworkInterfaceType == NetworkInterfaceType.Wireless80211 &&
                        Guid.TryParse(item.Id, out id) && id == adapter) {
                    alias = item.Name;
                    break;
                }
            }
            if (String.IsNullOrWhiteSpace(alias) || Array.Exists(unavailable, part => alias.Contains(part)))
                return NetworkResult("unavailable");
            var start = new ProcessStartInfo {
                FileName = Path.Combine(Environment.SystemDirectory, "netsh.exe"),
                Arguments = "wlan set profileparameter \"name=" + name + "\" \"interface=" + alias +
                    "\" cost=" + (requestedMetered ? "fixed" : "unrestricted"),
                UseShellExecute = false,
                CreateNoWindow = true
            };
            // netsh can print connection names. Keep stdout structured and avoid logging those names.
            start.RedirectStandardOutput = true;
            start.RedirectStandardError = true;
            using (var process = Process.Start(start)) {
                if (process == null) return NetworkResult("unavailable");
                process.BeginOutputReadLine();
                process.BeginErrorReadLine();
                if (!process.WaitForExit(2600)) {
                    try { process.Kill(); } catch (InvalidOperationException) {}
                    return NetworkResult("unconfirmed");
                }
                if (process.ExitCode != 0) return NetworkResult("denied");
            }
        }
        int attempts = change ? 8 : 1;
        for (int i = 0; i < attempts; i++) {
            var current = NetworkInformation.GetInternetConnectionProfile();
            if (current == null || current.NetworkAdapter == null ||
                    current.NetworkAdapter.NetworkAdapterId != adapter || current.ProfileName != name)
                return NetworkResult("changed");
            var cost = current.GetConnectionCost().NetworkCostType;
            if (cost != NetworkCostType.Unknown) {
                bool metered = cost == NetworkCostType.Fixed || cost == NetworkCostType.Variable;
                if (!change || requestedMetered == metered)
                    return NetworkResult("ok", metered, token);
            }
            if (i + 1 < attempts) Thread.Sleep(130);
        }
        return NetworkResult("unconfirmed");
    }

    static int NetworkResult(string status, bool metered = false, string token = "")
    {
        Console.WriteLine("{\"status\":\"" + status + "\",\"metered\":" + (metered ? "true" : "false") +
            ",\"token\":\"" + token + "\"}");
        return 0;
    }

    static int Failure()
    {
        Console.WriteLine("{\"status\":\"error\"}");
        return 1;
    }
}