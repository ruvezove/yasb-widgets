using System;
using System.Collections.Generic;
using System.Globalization;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using Microsoft.Win32;

internal static class PhonePowerRegistry {
    private const string RegistryPath = @"Software\RuveMedia\Integrations\YASB";
    private const string RequestKey = "powerCarouselRequest";
    private const string AckKey = "powerCarouselAck";
    private const string StateKey = "powerCarouselState";
    private static readonly Regex Id = new Regex(@"\A[0-9a-f]{32}\z", RegexOptions.CultureInvariant);
    // Only these flat keys and plain ASCII scalar values occur in the wire contract.
    private static readonly Regex Field = new Regex(@"\G\s*""(v|id|instance|powerCarouselEnabled|generation)""\s*:\s*(?:""([0-9a-f]{32})""|(true|false|[0-9]{1,10}))\s*([,}])", RegexOptions.CultureInvariant);
    internal sealed class Request {
        public string id { get; set; }
        public string instance { get; set; }
        public int generation { get; set; }
        public bool powerCarouselEnabled { get; set; }
    }
    internal static Request ParseRequest(string raw) {
        if (String.IsNullOrEmpty(raw) || raw.Length > 512) return null;
        int start = 0; while (start < raw.Length && Char.IsWhiteSpace(raw[start])) ++start;
        if (start == raw.Length || raw[start++] != '{') return null;
        var fields = new Dictionary<string,string>(StringComparer.Ordinal);
        bool ended = false;
        while (start < raw.Length) {
            var m = Field.Match(raw, start);
            if (!m.Success || fields.ContainsKey(m.Groups[1].Value)) return null;
            var key = m.Groups[1].Value;
            bool quoted = m.Groups[2].Success;
            if (quoted != (key == "id" || key == "instance")) return null;
            fields.Add(key, quoted ? m.Groups[2].Value : m.Groups[3].Value);
            start += m.Length;
            if (m.Groups[4].Value == "}") { ended = true; break; }
        }
        if (!ended || raw.Substring(start).Trim().Length != 0 || fields.Count != 5 ||
            fields["v"] != "1" || !Id.IsMatch(fields["id"]) || !Id.IsMatch(fields["instance"])) return null;
        int g;
        if (!Int32.TryParse(fields["generation"],NumberStyles.None,CultureInfo.InvariantCulture,out g) ||
            g <= 0 || g.ToString(CultureInfo.InvariantCulture) != fields["generation"]) return null;
        var e = fields["powerCarouselEnabled"];
        if (e != "true" && e != "false") return null;
        return new Request {id=fields["id"],instance=fields["instance"],generation=g,powerCarouselEnabled=(e=="true")};
    }

    internal static bool SafeAcl(RegistrySecurity security, SecurityIdentifier user) {
        var system = new SecurityIdentifier(WellKnownSidType.LocalSystemSid,null);
        if (!security.AreAccessRulesProtected || !user.Equals(security.GetOwner(typeof(SecurityIdentifier)))) return false;
        bool ownerControl=false,systemControl=false;
        foreach (RegistryAccessRule rule in security.GetAccessRules(true,true,typeof(SecurityIdentifier))) {
            if (rule.IsInherited || rule.AccessControlType != AccessControlType.Allow ||
                (!user.Equals(rule.IdentityReference) && !system.Equals(rule.IdentityReference))) return false;
            if ((rule.RegistryRights & RegistryRights.FullControl) == RegistryRights.FullControl) {
                if (user.Equals(rule.IdentityReference)) ownerControl=true;
                if (system.Equals(rule.IdentityReference)) systemControl=true;
            }
        }
        return ownerControl && systemControl;
    }

    internal sealed class State {
        public int v { get; set; }
        public string instance { get; set; }
        public bool effective { get; set; }
        public int generation { get; set; }
        public long heartbeatUnixMs { get; set; }
    }

    internal static bool FreshEquivalent(JavaScriptSerializer json,string prior,State state) {
        if (String.IsNullOrEmpty(prior) || prior.Length > 512) return false;
        try {
            var p=json.Deserialize<State>(prior);
            return p!=null && p.v==1 && p.instance==state.instance && p.effective==state.effective &&
                p.generation==state.generation && p.heartbeatUnixMs>0 && p.heartbeatUnixMs<=state.heartbeatUnixMs &&
                state.heartbeatUnixMs-p.heartbeatUnixMs<1700;
        } catch { return false; }
    }

    static object Exchange(string[] args) {
        if (args.Length != 5 || args[0] != "exchange" || (args[1] != "-" && !Id.IsMatch(args[1])) ||
            (args[2] != "0" && args[2] != "1") || (args[4] != "-" && !Id.IsMatch(args[4]))) return new {ok=false,reason="invalid"};
        int generation;
        if (!Int32.TryParse(args[3],NumberStyles.None,CultureInfo.InvariantCulture,out generation) ||
            (args[4] != "-" && generation <= 0) || (args[1] == "-" && generation != 0))
            return new {ok=false,reason="invalid"};
        var json=new JavaScriptSerializer();
        using (var user=WindowsIdentity.GetCurrent())
        using (var registry=RegistryKey.OpenBaseKey(RegistryHive.CurrentUser,RegistryView.Registry64))
        using (var key=registry.OpenSubKey(RegistryPath,RegistryKeyPermissionCheck.ReadWriteSubTree,
                                      RegistryRights.ReadKey|RegistryRights.SetValue|RegistryRights.ReadPermissions)) {
            if (key==null) return new {ok=false,reason="unavailable"};
            if (!SafeAcl(key.GetAccessControl(AccessControlSections.Owner|AccessControlSections.Access),user.User))
                return new {ok=false,reason="acl"};
            string instance=args[1]=="-" ? Guid.NewGuid().ToString("N") : args[1];
            bool effective=args[2]=="1";
            var raw=key.GetValue(RequestKey,null,RegistryValueOptions.DoNotExpandEnvironmentNames) as string;
            var request=ParseRequest(raw);
            if (request != null && request.instance != instance) request=null;
            long now=DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
            var state=new State {v=1,instance=instance,effective=effective,generation=generation,heartbeatUnixMs=now};
            var prior=key.GetValue(StateKey,null,RegistryValueOptions.DoNotExpandEnvironmentNames) as string;
            if (!FreshEquivalent(json,prior,state))
                key.SetValue(StateKey,json.Serialize(state),RegistryValueKind.String);
            string acknowledged = "";
            if (args[4] != "-" && request != null && request.id == args[4] &&
                request.generation == generation) {
                acknowledged=args[4];
                key.SetValue(AckKey,json.Serialize(new {v=1,id=request.id,powerCarouselEnabled=effective}),RegistryValueKind.String);
            }
            return new {ok=true,instance,request,acknowledged};
        }
    }

    public static void Main(string[] args) {
        Console.OutputEncoding=new UTF8Encoding(false);
        object result;
        try { result=Exchange(args); }
        catch (System.Security.SecurityException) { result=new {ok=false,reason="acl"}; }
        catch (UnauthorizedAccessException) { result=new {ok=false,reason="acl"}; }
        catch { result=new {ok=false,reason="unavailable"}; }
        Console.WriteLine(new JavaScriptSerializer().Serialize(result));
    }
}
