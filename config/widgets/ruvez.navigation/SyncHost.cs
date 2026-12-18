using System;
using System.IO;
using System.Diagnostics;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Security.Cryptography;
using System.Security.AccessControl;
using System.Security.Principal;

internal static class SyncHost {
    static void Require(bool ok) { if(!ok) throw new InvalidOperationException(); }
    static readonly string sid = WindowsIdentity.GetCurrent().User.Value;
    static readonly string[] allowedSids = { sid, "S-1-3-4", "S-1-5-18", "S-1-5-32-544" };
    const int WriteMask = 0x520d0156;

    static void Plain(string path, bool dir) {
        var full=Path.GetFullPath(path);
        for(string p=full; !String.IsNullOrEmpty(p); p=Path.GetDirectoryName(p)) {
            var attrs=File.GetAttributes(p);
            Require((attrs & FileAttributes.ReparsePoint)==0);
            Require(((attrs & FileAttributes.Directory)!=0)==(p!=full || dir));
        }
    }
    static void Protected(string path, bool dir, bool pythonRuntime = false) {
        Plain(path,dir);
        FileSystemSecurity sec = dir
            ? (FileSystemSecurity)Directory.GetAccessControl(path,AccessControlSections.Access|AccessControlSections.Owner)
            : File.GetAccessControl(path,AccessControlSections.Access|AccessControlSections.Owner);
        var owner=((SecurityIdentifier)sec.GetOwner(typeof(SecurityIdentifier))).Value;
        Require(pythonRuntime ? allowedSids.Contains(owner) : owner==sid);
        var dacl=new RawSecurityDescriptor(sec.GetSecurityDescriptorBinaryForm(),0).DiscretionaryAcl;
        Require(dacl!=null && dacl.Count<=128);
        foreach(GenericAce a in dacl) {
            if((a.AceFlags&AceFlags.InheritOnly)!=0)continue;
            var q=a as QualifiedAce;
            if(q==null)throw new InvalidOperationException();
            if(q.AceQualifier==AceQualifier.AccessDenied)continue;
            Require(q.AceQualifier==AceQualifier.AccessAllowed && a is CommonAce && !q.IsCallback);
            Require((q.AccessMask & WriteMask)==0 || allowedSids.Contains(q.SecurityIdentifier.Value));
        }
    }
    static string HexSha(Stream f) {
        using(var sha=SHA256.Create())return BitConverter.ToString(sha.ComputeHash(f)).Replace("-","").ToLowerInvariant();
    }
    static string Read(string path) {
        Protected(path,false);
        var f=new FileInfo(path);
        Require(f.Length>0 && f.Length<=2048);
        return File.ReadAllText(path,new UTF8Encoding(false,true)).Trim();
    }
    static string Quote(string constantOrPath) {
        Require(constantOrPath.IndexOfAny(new[]{'"','\r','\n','\0'})<0 && !constantOrPath.EndsWith("\\"));
        return "\"" + constantOrPath + "\"";
    }
    public static int Main(string[] a) {
        Console.OutputEncoding = new UTF8Encoding(false);
        try {
            Require(a.Length>0);
            bool stage=a[0]=="stage";
            bool status=a[0]=="status";
            Require((stage && a.Length==1) ||
                (a.Length==3 && Regex.IsMatch(a[1],@"\A[1-9][0-9]{0,9}\z") &&
                  ((a[0]=="handoff" && Regex.IsMatch(a[2],@"\Av[0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9.-]{1,40})?\z")) ||
                   (status && Regex.IsMatch(a[2],@"\A[0-9a-f]{32}\z")))));
            string home=Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
            string conf=Path.Combine(home,".config");
            string trust=Path.Combine(conf,"ruvez-yasb-update");
            string here=AppDomain.CurrentDomain.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar);
            string official=Path.Combine(conf,@"yasb\widgets\ruvez.navigation");
            Require(String.Equals(here,official,StringComparison.OrdinalIgnoreCase));
            Protected(conf,true);Protected(trust,true);
            var python=Read(Path.Combine(trust,"python-path.txt"));
            var pin=Read(Path.Combine(trust,"python-sha256.txt"));
            Require(Regex.IsMatch(python,@"\A[A-Za-z]:[\\/][^:\x00-\x1f*?""<>|]+[\\/]python\.exe\z",RegexOptions.IgnoreCase));
            Require(Regex.IsMatch(pin,@"\A[a-f0-9]{64}\z"));
            python=Path.GetFullPath(python);
            Protected(python,false,true);
            var runtimeDir=Path.GetDirectoryName(python);
            Protected(runtimeDir,true,true);
            foreach(var dll in Directory.EnumerateFiles(runtimeDir,"python*.dll"))
                Protected(dll,false,true);
            // Deny writes to the exact interpreter file until its child exits.
            using(var verified=new FileStream(python,FileMode.Open,FileAccess.Read,FileShare.Read)) {
                Require(HexSha(verified)==pin);
                var target=Path.Combine(here,stage?"SignedChannel.py":"InstallChannel.py");
                Protected(here,true); Protected(target,false);
                string cmd="-E -s -S -B -X utf8 "+Quote(target)+(stage ? " stage" : " "+a[0]+" "+Quote(a[1])+" "+Quote(a[2]));
                var ps=new ProcessStartInfo(python,cmd){
                    UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true,RedirectStandardError=false,
                    StandardOutputEncoding=Encoding.UTF8,WorkingDirectory=here
                };
                ps.EnvironmentVariables["PATH"]=runtimeDir+";"+Environment.SystemDirectory;
                foreach(string n in ps.EnvironmentVariables.Keys.Cast<string>().Where(x=>x.StartsWith("PYTHON",StringComparison.OrdinalIgnoreCase)).ToArray())
                    ps.EnvironmentVariables.Remove(n);
                using(var child=Process.Start(ps)) {
                    var output=child.StandardOutput.ReadToEndAsync();
                    Require(child.WaitForExit(65000) && output.Wait(2000) && output.Result.Length<=16384);
                    Console.Write(output.Result);
                    return child.ExitCode;
                }
            }
        } catch {
            Console.WriteLine("{\"ok\":false,\"error\":\"Локальный Python или права обновления не прошли проверку. YASB не перезапускался.\"}");
            return 2;
        }
    }
}
