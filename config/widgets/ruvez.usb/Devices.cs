using System;
using System.Collections.Generic;
using System.Web.Script.Serialization;
using System.Runtime.InteropServices;
using System.Text;
using System.Linq;

class Devices {
    [StructLayout(LayoutKind.Sequential)]
    struct Key {public Guid id;public uint index;}
    [DllImport("cfgmgr32.dll",CharSet=CharSet.Unicode)]
    static extern int CM_Get_Device_ID_List_SizeW(out int size,string filter,uint flags);
    [DllImport("cfgmgr32.dll",CharSet=CharSet.Unicode)]
    static extern int CM_Get_Device_ID_ListW(string filter,IntPtr list,int size,uint flags);
    [DllImport("cfgmgr32.dll",CharSet=CharSet.Unicode)]
    static extern int CM_Locate_DevNodeW(out uint node,string name,uint flags);
    [DllImport("cfgmgr32.dll",CharSet=CharSet.Unicode)]
    static extern int CM_Get_DevNode_PropertyW(uint node,ref Key key,out uint kind,byte[] data,ref uint length,uint flags);
    static string Info(uint node,uint field,string guid="a45c254e-df1c-4efd-8020-67d146a850e0"){
        var key=new Key{id=new Guid(guid),index=field};
        uint len=2048,kind;byte[] buffer=new byte[len];
        return CM_Get_DevNode_PropertyW(node,ref key,out kind,buffer,ref len,0)==0&&kind==18?Encoding.Unicode.GetString(buffer,0,(int)len).TrimEnd('\0'):"";
    }
    static void Main(){
        Console.OutputEncoding=new UTF8Encoding(false);
        int size;const uint flags=0x101;
        if(CM_Get_Device_ID_List_SizeW(out size,"USB",flags)!=0)return;
        IntPtr ptr=Marshal.AllocHGlobal(size*2);
        var result=new List<object>();
        try{
            if(CM_Get_Device_ID_ListW("USB",ptr,size,flags)!=0)return;
            foreach(string id in Marshal.PtrToStringUni(ptr,size).Split('\0')){
                if(!id.StartsWith(@"USB\VID_")||id.Contains("&MI_"))continue;
                uint node;if(CM_Locate_DevNodeW(out node,id,0)!=0)continue;
                string name=Info(node,4,"540b947e-8b40-45bc-a8a2-6a0b894cbda2");
                if(name=="")name=Info(node,14);
                if(name=="")name=Info(node,2);
                string location=Info(node,15);
                result.Add(new{title=name,port=(location==""?"USB":location)+"  ·  "+id.Split('\\')[1]});
            }
        }finally{Marshal.FreeHGlobal(ptr);}
        Console.WriteLine(new JavaScriptSerializer().Serialize(result));
    }
}
