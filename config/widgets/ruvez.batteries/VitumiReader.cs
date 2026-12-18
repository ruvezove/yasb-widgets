using System;
using System.IO;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;

public static class VitumiReader {
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
    static extern SafeFileHandle CreateFile(string path,uint access,uint share,IntPtr security,uint mode,uint flags,IntPtr template);
    [DllImport("hid.dll")] static extern bool HidD_GetProductString(SafeFileHandle handle, byte[] buffer,int size);
    [DllImport("hid.dll")] static extern bool HidD_GetPreparsedData(SafeFileHandle handle,out IntPtr data);
    [DllImport("hid.dll")] static extern bool HidD_FreePreparsedData(IntPtr data);
    [DllImport("hid.dll")] static extern int HidP_GetCaps(IntPtr data,[Out] ushort[] caps);
    [DllImport("kernel32.dll")] static extern bool CancelIoEx(SafeFileHandle handle,IntPtr request);

    public static int[] Decode(byte[] b) {
        if (b == null || b.Length != 65 || b[0]!=0 || b[1]!=0x55 || b[2]!=0xbb || b[3]!=0x80 || b[4]!=0x20)
            return null;
        int flags=b[5], percent=b[6];
        if (flags==255 || percent<1 || percent>100) return null;
        return new int[] {percent, (flags & 0xc0)==0x80 ? 1 : 0};
    }
    public static byte[] Status(string id) {
        if (!id.StartsWith(@"HID\VID_056D&PID_00B9&MI_02\",StringComparison.OrdinalIgnoreCase)) return null;
        string path=@"\\?\"+id.Replace('\\','#')+"#{4d1e55b2-f16f-11cf-88cb-001111000030}";
        using (var handle=CreateFile(path,0xc0000000,3,IntPtr.Zero,3,0x40000000,IntPtr.Zero)) {
            if (handle.IsInvalid) return null;
            var name=new byte[256];
            if (!HidD_GetProductString(handle,name,name.Length) || Encoding.Unicode.GetString(name).TrimEnd('\0')!="VCAMO12") return null;
            IntPtr data;
            if (!HidD_GetPreparsedData(handle,out data)) return null;
            try {
                var caps=new ushort[32];
                if (HidP_GetCaps(data,caps)!=0x110000 || caps[0]!=1 || caps[1]!=192 || caps[2]!=65 || caps[3]!=65) return null;
            } finally { HidD_FreePreparsedData(data); }
            using(var stream=new FileStream(handle,FileAccess.ReadWrite,65,true)) {
                byte[] request=new byte[65];
                request[1]=0x55; request[2]=0xaa; request[3]=0x80;
                var write=stream.BeginWrite(request,0,65,null,null);
                if (!write.AsyncWaitHandle.WaitOne(500)) { CancelIoEx(handle,IntPtr.Zero); return null; }
                stream.EndWrite(write);
                var timer=Stopwatch.StartNew();
                while (timer.ElapsedMilliseconds<700) {
                    byte[] reply=new byte[65];
                    var read=stream.BeginRead(reply,0,65,null,null);
                    if (!read.AsyncWaitHandle.WaitOne(700)) { CancelIoEx(handle,IntPtr.Zero); break; }
                    if (stream.EndRead(read)==65 && reply[1]==0x55 && reply[2]==0xbb && reply[3]==0x80) return reply;
                }
            }
        }
        return null;
    }
}
