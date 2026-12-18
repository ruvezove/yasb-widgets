using System;
using Windows.ApplicationModel.DataTransfer;
using Windows.Storage.Streams;
using System.Linq;
using System.IO;
using System.Drawing;
using System.Collections.Generic;
using System.Web.Script.Serialization;
class History {
 static uint Read(DataReaderLoadOperation op){
  while(op.Status==Windows.Foundation.AsyncStatus.Started)System.Threading.Thread.Sleep(5);
  return op.GetResults();
 }
 static T Wait<T>(Windows.Foundation.IAsyncOperation<T> op){
  while(op.Status==Windows.Foundation.AsyncStatus.Started)System.Threading.Thread.Sleep(8);
  return op.GetResults();
 }
 [STAThread] static void Main(string[] args) {
  Console.OutputEncoding=new System.Text.UTF8Encoding(false);
  try {
   var history=Wait(Clipboard.GetHistoryItemsAsync());
   if(history.Status!=ClipboardHistoryItemsResultStatus.Success){Environment.ExitCode=1;return;}
   var list=new List<object>();
   foreach(var item in history.Items){
    if(args.Length==2){
     if(item.Id!=args[1])continue;
     if(args[0]=="copy")Console.WriteLine(Clipboard.SetHistoryItemAsContent(item));else if(args[0]=="delete")Console.WriteLine(Clipboard.DeleteItemFromHistory(item));
     return;
    }
    var data=item.Content;
    string title="Clipboard item",image="";
    try {
     if(data.Contains(StandardDataFormats.Bitmap)){
      title="Image";
      var reference=Wait(data.GetBitmapAsync());
      using(var stream=Wait(reference.OpenReadAsync())){
       if(stream.Size<5000000){
        using(var reader=new DataReader(stream)){
         var size=Read(reader.LoadAsync((uint)stream.Size));
         var bytes=new byte[size];reader.ReadBytes(bytes);
         using(var input=new MemoryStream(bytes))
         using(var source=Image.FromStream(input)){
          double factor=Math.Min(1,Math.Min(152.0/source.Width,128.0/source.Height));
          using(var thumb=new Bitmap(source,Math.Max(1,(int)(source.Width*factor)),Math.Max(1,(int)(source.Height*factor))))
          using(var png=new MemoryStream()){
           thumb.Save(png,System.Drawing.Imaging.ImageFormat.Png);
           image="data:image/png;base64,"+Convert.ToBase64String(png.ToArray());
           title=source.Width+" × "+source.Height;
          }
         }
        }
       }
      }
     }else if(data.Contains(StandardDataFormats.Text)){
      title=Wait(data.GetTextAsync());
      if(title.Length>240)title=title.Substring(0,240);
     }else title=String.Join(", ",data.AvailableFormats.Take(3));
    }catch{}
    list.Add(new {id=item.Id,title,image});
   }
   Console.WriteLine(new JavaScriptSerializer{MaxJsonLength=100000000}.Serialize(list));
  }catch(Exception e){Console.Error.WriteLine(e.HResult.ToString("X"));Environment.ExitCode=1;}
 }
}
