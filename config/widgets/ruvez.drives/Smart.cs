using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Collections.Generic;
using System.Numerics;
using Microsoft.Win32.SafeHandles;
using System.Web.Script.Serialization;
using System.Management;
using System.Linq;

class Smart {
    [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
    static extern SafeFileHandle CreateFile(string name,uint access,uint share,IntPtr security,int creation,int flags,IntPtr template);
    [DllImport("kernel32.dll",SetLastError=true)]
    static extern bool DeviceIoControl(SafeFileHandle disk,int code,byte[] input,int size,[Out]byte[] output,int capacity,out int returned,IntPtr overlap);
    static readonly List<object> rows=new List<object>();
    static void Add(string label,object value){rows.Add(new {label,value=value.ToString()});}
    static BigInteger Counter(byte[] data,int i){
        byte[] b=new byte[17];Buffer.BlockCopy(data,32+16*i,b,0,16);return new BigInteger(b);
    }
    static void Parse(byte[] b){
        Add("Critical warning","0x"+b[0].ToString("X2"));
        int kelvin=BitConverter.ToUInt16(b,1);
        if(kelvin>0)Add("Temperature",(kelvin-273)+" °C");
        Add("Available spare",b[3]+" %");Add("Spare threshold",b[4]+" %");Add("Percentage used",b[5]+" %");
        Add("Total read",((double)Counter(b,0)*.000000512).ToString("N2")+" TB");
        Add("Total written",((double)Counter(b,1)*.000000512).ToString("N2")+" TB");
        string[] names={"Data units read","Data units written","Host read commands","Host write commands","Controller busy (min)","Power cycles","Power-on hours","Unsafe shutdowns","Media errors","Error log entries"};
        for(int i=0;i<names.Length;i++)Add(names[i],Counter(b,i));
        Add("Warning temperature (min)",BitConverter.ToUInt32(b,192));
        Add("Critical temperature (min)",BitConverter.ToUInt32(b,196));
        for(int i=0;i<8;i++){int k=BitConverter.ToUInt16(b,200+2*i);if(k>0&&k<65535)Add("Sensor "+(i+1),(k-273)+" °C");}
        for(int i=0;i<4;i++)Add("Thermal "+(1+i%2)+(i<2?" transitions":" time (s)"),BitConverter.ToUInt32(b,216+4*i));
    }
    static byte[] Query(SafeFileHandle disk,int property,int protocol,int type,int request,int length){
        byte[] q=new byte[48+length],output=new byte[48+length];
        Buffer.BlockCopy(new int[]{property,0,protocol,type,request,0,40,length},0,q,0,32);
        int bytes;
        if(!DeviceIoControl(disk,0x2d1400,q,q.Length,output,output.Length,out bytes,IntPtr.Zero)||bytes<48)return null;
        int offset=8+BitConverter.ToInt32(output,24);
        if(offset<48||offset>bytes-length||BitConverter.ToInt32(output,28)<length)return null;
        byte[] data=new byte[length];Buffer.BlockCopy(output,offset,data,0,length);
        return data;
    }
    static void Main(string[] args){
        int n;
        if(args.Length!=1||!int.TryParse(args[0],out n)||n<0)return;
        Console.OutputEncoding=new System.Text.UTF8Encoding(false);
        string status="No S.M.A.R.T. data from this device.";
        using(var disk=CreateFile(@"\\.\PhysicalDrive"+n,0,3,IntPtr.Zero,3,0,IntPtr.Zero)){
            if(!disk.IsInvalid){
                var data=Query(disk,50,3,2,2,512)??Query(disk,49,3,2,2,512);
                if(data!=null&&data.Any(x=>x!=0)){
                    Parse(data);status="NVMe · Health log 02h";
                    for(int i=0;i<512;i+=16)Add("0x"+i.ToString("X3"),BitConverter.ToString(data,i,16).Replace("-"," "));
                }
            }else status="Drive unavailable.";
        }
        if(rows.Count==0){
            try{
                using(var q=new ManagementObjectSearcher("SELECT PNPDeviceID FROM Win32_DiskDrive WHERE Index="+n))
                using(var devices=q.Get())
                foreach(ManagementObject dev in devices)
                using(dev){
                    string id=Convert.ToString(dev["PNPDeviceID"]);
                    if(id.Length==0)continue;
                    using(var a=new ManagementObjectSearcher(@"root\wmi","SELECT * FROM MSStorageDriver_FailurePredictData"))
                    using(var readings=a.Get())
                    foreach(ManagementObject info in readings)
                    using(info){
                        if(!info["InstanceName"].ToString().StartsWith(id,StringComparison.OrdinalIgnoreCase))continue;
                        var b=(byte[])info["VendorSpecific"];
                        for(int i=2;i<362&&i+11<b.Length;i+=12)if(b[i]!=0){
                            long raw=0;
                            for(int j=5;j<=10;j++)raw|=(long)b[i+j]<<(8*(j-5));
                            Add("ID "+b[i].ToString("X2"),b[i+3]+" / "+b[i+4]+" / "+raw);
                        }
                        status="ATA · Current / worst / raw";
                    }
                }
            }catch(ManagementException){}catch(UnauthorizedAccessException){}
        }
        Console.WriteLine(new JavaScriptSerializer().Serialize(new{status,rows}));
    }
}
