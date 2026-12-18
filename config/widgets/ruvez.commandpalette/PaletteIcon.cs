using System;
using System.IO;
using System.Text;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class PaletteLinkMetadata {
    public sealed class Record {
        public string BasePath = "", Relative = "", Icon = "";
        public int IconIndex;
        public bool HasArguments, NetworkTarget, RunAsOtherUser;
    }

    static readonly byte[] LinkClass = {1,20,2,0,0,0,0,0,192,0,0,0,0,0,0,70};
    static uint Four(byte[] b,int n) { return BitConverter.ToUInt32(b,n); }
    static string CString(byte[] b,int start,int end,bool unicode) {
        if(start<0||start>=end||end>b.Length)return "";
        int n=start, step=unicode?2:1;
        while(n+step<=end&&n-start<4096) {
            if(b[n]==0&&(!unicode||b[n+1]==0)) break;
            n+=step;
        }
        return (unicode?Encoding.Unicode:Encoding.Default).GetString(b,start,n-start);
    }

    public static Record Read(string path) {
        try {
            byte[] b;
            using(var file=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)) {
                if(file.Length<76||file.Length>1024*1024)return null;
                b=new byte[(int)file.Length];
                int offset=0;
                while(offset<b.Length) {
                    int n=file.Read(b,offset,b.Length-offset);
                    if(n==0)return null;
                    offset+=n;
                }
            }
            if(Four(b,0)!=76)return null;
            for(int i=0;i<LinkClass.Length;i++)if(LinkClass[i]!=b[4+i])return null;
            uint flags=Four(b,20);
            var result=new Record {IconIndex=BitConverter.ToInt32(b,56),RunAsOtherUser=(flags&0x2000)!=0};
            int at=76;
            if((flags&1)!=0) {
                if(at+2>b.Length)return null;
                at+=2+BitConverter.ToUInt16(b,at);
            }
            if((flags&2)!=0) {
                if(at+28>b.Length)return null;
                uint size=Four(b,at), head=Four(b,at+4);
                if(head<28||size<head||size>b.Length-at)return null;
                uint linkInfoFlags=Four(b,at+8);
                result.NetworkTarget=(linkInfoFlags&2)!=0;
                if((linkInfoFlags&1)!=0&&(flags&0x100)==0&&!result.NetworkTarget) {
                    bool unicode=head>=36&&Four(b,at+28)!=0;
                    uint p=Four(b,at+(unicode?28:16)), tail=Four(b,at+(unicode?32:24));
                    if(p>=head&&p<size) {
                        string root=CString(b,at+(int)p,at+(int)size,unicode);
                        string suffix=tail>=head&&tail<size?CString(b,at+(int)tail,at+(int)size,unicode):"";
                        result.BasePath=root;
                        if(!String.IsNullOrEmpty(root)&&!String.IsNullOrEmpty(suffix)&&
                           !root.EndsWith(suffix,StringComparison.OrdinalIgnoreCase)&&!Path.IsPathRooted(suffix))
                            result.BasePath=Path.Combine(root,suffix);
                    }
                }
                at+=(int)size;
            }
            bool wide=(flags&0x80)!=0;
            for(uint bit=4;bit<=64;bit<<=1) {
                if((flags&bit)==0)continue;
                if(at+2>b.Length)return null;
                int bytes=BitConverter.ToUInt16(b,at)*(wide?2:1);
                at+=2;
                if(bytes>b.Length-at)return null;
                if(bit==32)result.HasArguments=bytes!=0;
                // Skip arguments and working directory without decoding or returning them.
                if(bytes<=4096&&(bit==8||bit==64)) {
                    string value=(wide?Encoding.Unicode:Encoding.Default).GetString(b,at,bytes).TrimEnd('\0');
                    if(bit==8)result.Relative=value; else result.Icon=value;
                }
                at+=bytes;
            }
            while(at<=b.Length-8) {
                uint size=Four(b,at), signature=Four(b,at+4);
                if(size<8||size>b.Length-at)break;
                if(size>=788&&(signature==0xA0000001||signature==0xA0000007)) {
                    string value=CString(b,at+268,at+788,true);
                    if(String.IsNullOrEmpty(value))value=CString(b,at+8,at+268,false);
                    if(signature==0xA0000001&&String.IsNullOrEmpty(result.BasePath))result.BasePath=value;
                    if(signature==0xA0000007&&String.IsNullOrEmpty(result.Icon))result.Icon=value;
                }
                at+=(int)size;
            }
            result.NetworkTarget=result.NetworkTarget||result.BasePath.StartsWith(@"\\",StringComparison.Ordinal)
                ||result.Relative.StartsWith(@"\\",StringComparison.Ordinal);
            return result;
        } catch(IOException) {return null;} catch(UnauthorizedAccessException) {return null;}
          catch(ArgumentException) {return null;} catch(NotSupportedException) {return null;}
    }

    [DllImport("user32.dll",EntryPoint="PrivateExtractIconsW",CharSet=CharSet.Unicode)]
    static extern uint Extract(string path,int index,int cx,int cy,out IntPtr icon,out uint id,uint count,uint flags);
    [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr icon);
    public static byte[] IconPng(string path,int index) {
        IntPtr icon=IntPtr.Zero;
        uint id;
        try {
            if(Extract(path,index,32,32,out icon,out id,1,0)!=1||icon==IntPtr.Zero)return null;
            using(var source=Icon.FromHandle(icon))
            using(var bitmap=source.ToBitmap())
            using(var bytes=new MemoryStream()) {
                bitmap.Save(bytes,ImageFormat.Png);
                return bytes.ToArray();
            }
        } finally {if(icon!=IntPtr.Zero)DestroyIcon(icon);}
    }
}
