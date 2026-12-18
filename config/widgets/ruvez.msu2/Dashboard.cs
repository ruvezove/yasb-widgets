using System;
using System.Drawing;
using System.IO;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Linq;
using Forms=System.Windows.Forms;
using SW=System.Diagnostics.Stopwatch;

partial class Screen {
    static string statsPath { get {return Path.Combine(home,"NetworkStats.tmp");} }
    static long rx,tx,lastSave;
    static void LoadStats(){
        string[] data=Local("NetworkStats.tmp",int.MaxValue).Split('|');
        if(data.Length==2){long.TryParse(data[0],out rx);long.TryParse(data[1],out tx);}
    }
    static void Account(long down,long up){
        if(DateTime.UtcNow.Ticks-lastSave>10000000 && Local("reset-network",int.MaxValue)=="reset"){
            rx=tx=lastSave=0;
            File.Delete(Path.Combine(home,"reset-network"));
        }
        rx+=down;tx+=up;
        long now=DateTime.UtcNow.Ticks;
        if(now-lastSave>10000000){
            string tmp=statsPath+".new";
            File.WriteAllText(tmp,rx+"|"+tx);
            if(File.Exists(statsPath))File.Replace(tmp,statsPath,null);else File.Move(tmp,statsPath);
            lastSave=now;
        }
    }
    static string Bytes(long value){
        double n=value;int unit=0;
        while(n>=1024&&unit<4){n/=1024;unit++;}
        return n.ToString(n<10?"0.00":"0.0")+"BKMGT"[unit];
    }
    static void Fit(string value,int x,int y,int span,int size,Color color){
        int max=Math.Max(1,(int)(span/(size*.61)));
        string s=value.Length>max?value.Substring(0,max):value;
        Text(s,x,y,size,color);
    }
    static string Percent(int i){return Sensor(i)=="--"?"--":Sensor(i)+" %";}
    static string Power(){return Sensor(3)=="--"?"--":Sensor(3)+"W";}
    static readonly Color InfoMuted=Color.FromArgb(166,175,188), InfoLine=Color.FromArgb(38,45,54);
    static void InfoText(string value,Rectangle box,int max,Color color,bool center=false){
        if(box.Width<=0||box.Height<6)return;
        string s=String.IsNullOrWhiteSpace(value)?"—":value.Trim();
        using(var format=new StringFormat(StringFormat.GenericTypographic))
        using(var brush=new SolidBrush(color)){
            format.LineAlignment=StringAlignment.Center;
            format.Alignment=center?StringAlignment.Center:StringAlignment.Near;
            format.Trimming=StringTrimming.EllipsisCharacter;
            format.FormatFlags=StringFormatFlags.NoWrap|StringFormatFlags.LineLimit;
            for(int px=Math.Min(max,box.Height-1);px>=6;px--){
                using(var font=new Font("Segoe UI",px,FontStyle.Bold,GraphicsUnit.Pixel)){
                    SizeF measured=g.MeasureString(s,font,1000,format);
                    if(px>6&&(measured.Width>box.Width||font.GetHeight(g)>box.Height))continue;
                    g.DrawString(s,font,brush,box,format);
                    return;
                }
            }
        }
    }
    static string InfoValue(string value){return value=="--"?"—":value;}
    static string InfoPercent(string value){return InfoValue(value).Replace(" %","%");}
    static void InfoRule(int x,int y,int width){
        using(var b=new SolidBrush(InfoLine))g.FillRectangle(b,x,y,width,1);
    }
    static void InfoHeader(string title,int height){
        InfoText(title,new Rectangle(5,1,w-10,height-3),Portrait?12:13,cyan);
        InfoRule(5,height-1,w-10);
    }
    static void InfoCell(Rectangle box,string label,string value,bool primary=false){
        int labels=box.Height>=22?11:8;
        InfoText(label,new Rectangle(box.X,box.Y,box.Width,labels),labels,InfoMuted);
        InfoText(InfoValue(value),new Rectangle(box.X,box.Y+labels,box.Width,box.Height-labels),box.Height>=24?21:15,primary?cyan:Color.White);
    }
    static void InfoGrid(string title,string[] labels,string[] values){
        int head=Portrait?19:h==80?17:13, columns=Portrait?2:labels.Length>=7?4:3;
        InfoHeader(title,head);
        int rows=(labels.Length+columns-1)/columns;
        int gap=Portrait?7:9, cell=(w-10-(columns-1)*gap)/columns, step=(h-head-4)/rows;
        for(int i=0;i<labels.Length;i++){
            int x=5+(i%columns)*(cell+gap),y=head+2+i/columns*step;
            InfoCell(new Rectangle(x,y,cell,step-1),labels[i],values[i],i==0);
        }
    }
    static void Stats(string mode){
        long a=idle,b=kernel,c=user;
        GetSystemTimes(out idle,out kernel,out user);
        long total=kernel+user-b-c;
        string cpu=total>0?Math.Round(100.0*(total-idle+a)/total)+"%":"—";
        ulong[] mem=new ulong[8];mem[0]=64;
        string ram=GlobalMemoryStatusEx(mem)?(mem[0]>>32)+"%":"—";
        var disk=new DriveInfo(Environment.SystemDirectory.Substring(0,1));
        string used=Math.Round(100.0*(disk.TotalSize-disk.TotalFreeSpace)/disk.TotalSize)+"%";
        string gpu=InfoPercent(Percent(0)),vram=InfoPercent(Percent(1));
        if(mode=="Polling")InfoGrid("Частота опроса",new[]{"ЦП","ГП","ОЗУ","VRAM","Экран","Мышь","АКБ"},
            new[]{cpu,gpu,ram,vram,hz>1?hz+" Гц":"—",mouseHz>0?mouseHz+" Гц":"—",Power()});
        else if(mode=="System & Temp")InfoGrid("Температура и нагрузка",new[]{"ЦП","ЦП · °C","ГП","ГП · °C","ОЗУ","ОЗУ · °C","Диск C:","АКБ"},
            new[]{cpu,InfoTemperature(cpuTemp),gpu,InfoTemperature(Sensor(2)=="--"?gpuTemp:Sensor(2)),ram,InfoTemperature(ramTemp),used,Power()});
        else InfoGrid("Система",new[]{"ЦП","ГП","ОЗУ","VRAM","Диск "+disk.Name.Substring(0,2),"АКБ"},
            new[]{cpu,gpu,ram,vram,used,Power()});
    }
    static string InfoTemperature(string value){return InfoValue(value).TrimEnd('C','С','°',' ');}
    static void NetworkPage(bool stats){
        var a=counters;
        var b=Net();
        long now=SW.GetTimestamp();
        double dt=Math.Max(.001,(now-netTime)/(double)SW.Frequency);
        netTime=now;counters=b;
        long down=Math.Max(0,b[0]-a[0]),up=Math.Max(0,b[1]-a[1]);
        if(stats)Account(down,up);
        string signal=db<0?db+" dBm":Sensor(6);
        string[] labels={"↓ Вход","↑ Выход","Wi-Fi"}, values={Bytes((long)(down/dt))+"/с",Bytes((long)(up/dt))+"/с",signal};
        if(stats){labels=labels.Concat(new[]{"Принято","Отдано"}).ToArray();values=values.Concat(new[]{Bytes(rx),Bytes(tx)}).ToArray();}
        InfoGrid(stats?"Статистика сети":"Скорость сети",labels,values);
        int strength=0;
        if(db<0)strength=Math.Max(0,Math.Min(100,(db+100)*2));else int.TryParse(Sensor(6).TrimEnd('%'),out strength);
        InfoBar(5,h-3,w-10,2,Math.Max(0,Math.Min(100,strength))/100.0);
    }
    static void TimePage(bool ai){
        string weather=Local("weather-now.txt",7200);
        string phone=Local("phone-level.txt",45);
        string mobile=phone=="online"?"В сети":phone!=""&&phone!="-1"?phone+"%":"—";
        InfoClock(DateTime.Now,ai,weather,InfoPercent(Percent(4)),mobile,codex,claude);
    }
    static void InfoClock(DateTime now,bool ai,string weather,string pc,string phone,string codexValue,string claudeValue){
        int time=Portrait?h*27/100:h*46/100;
        int caption=Portrait?(w==60?12:16):(h==60?9:13);
        InfoText(now.ToString("HH:mm:ss"),new Rectangle(3,1,w-6,time),Portrait?25:39,cyan,true);
        InfoText(String.IsNullOrWhiteSpace(weather)?"Погода —":weather,new Rectangle(4,time+1,w-8,caption),12,Color.White,true);
        int line=time+caption+2;
        InfoRule(5,line,w-10);
        if(!ai&&!Portrait){
            int cell=(w-10)/3;
            InfoCell(new Rectangle(5,line+2,cell-4,h-line-3),"ПК",pc);
            InfoCell(new Rectangle(5+cell,line+2,cell-4,h-line-3),"Телефон",phone);
            InfoCell(new Rectangle(5+cell*2,line+2,cell,h-line-3),"Дата",now.ToString("dd.MM.yy"));
        }else{
            int cell=(w-14)/2, rows=(ai||Portrait)?2:1, row=(h-line-3)/rows;
            if(ai&&!Portrait){
                cell=(w-14)/4;row=h-line-3;
                InfoCell(new Rectangle(5,line+2,cell-1,row),"ПК",pc);
                InfoCell(new Rectangle(8+cell,line+2,cell-1,row),"Телефон",phone);
                InfoCell(new Rectangle(10+cell*2,line+2,cell-1,row),"Codex 5ч",codexValue);
                InfoCell(new Rectangle(12+cell*3,line+2,cell-1,row),"Claude",claudeValue);
            }else{
                InfoCell(new Rectangle(5,line+2,cell,row),"ПК",pc);
                InfoCell(new Rectangle(9+cell,line+2,cell,row),"Телефон",phone);
                if(ai){
                    InfoCell(new Rectangle(5,line+2+row,cell,row),"Codex 5ч",codexValue);
                    InfoCell(new Rectangle(9+cell,line+2+row,cell,row),"Claude",claudeValue);
                }else InfoText(now.ToString("dd.MM.yy"),new Rectangle(5,line+2+row,w-10,row),16,Color.White,true);
            }
        }
    }
    static void InfoBar(int x,int y,int span,int height,double ratio){
        using(var dim=new SolidBrush(InfoLine))
        using(var fill=new SolidBrush(cyan)){
            g.FillRectangle(dim,x,y,span,height);
            if(ratio>0)g.FillRectangle(fill,x,y,(int)Math.Round(span*Math.Min(1,ratio)),height);
        }
    }
    static void InfoDisks(DriveInfo[] disks,int start){
        int head=Portrait?19:15, count=Math.Min(3,disks.Length-start), step=(h-head-3)/Math.Max(1,count);
        InfoHeader("Диски",head);
        if(count==0){InfoText("Нет дисков",new Rectangle(5,head,w-10,h-head),16,InfoMuted,true);return;}
        for(int i=0;i<count;i++){
            DriveInfo d=disks[i+start];
            double ratio=(double)(d.TotalSize-d.TotalFreeSpace)/d.TotalSize;
            int y=head+1+i*step;
            int label=Portrait?23:39;
            InfoText(d.Name.Substring(0,2),new Rectangle(5,y,label,Portrait?step/2:step),Portrait?16:13,InfoMuted);
            int n=Portrait?32:40;
            InfoText(Math.Round(ratio*100)+"%",new Rectangle(w-n-5,y,n,Portrait?step/2:step),Portrait?17:14,Color.White,true);
            InfoBar(Portrait?5:5+label,y+(Portrait?step/2+3:step/2-2),Portrait?w-10:w-10-label-n,Portrait?6:4,ratio);
        }
    }
    static void InfoMicro(double level){
        int head=Portrait?19:15;
        InfoHeader("Микрофон",head);
        int content=h-head-5;
        if(level<0||Double.IsNaN(level)){
            InfoText("Нет сигнала",new Rectangle(5,head+1,w-10,content),17,InfoMuted,true);
            return;
        }
        double dbfs=20*Math.Log10(level);
        string number=level==0?"−∞":dbfs.ToString("0.0",System.Globalization.CultureInfo.InvariantCulture);
        int units=Portrait?20:11, bar=Portrait?8:5;
        InfoText(number,new Rectangle(5,head+1,w-10,content-units-bar-3),Portrait?38:32,Color.White,true);
        InfoText("dBFS",new Rectangle(5,h-bar-units-7,w-10,units),12,InfoMuted,true);
        InfoBar(5,h-bar-4,w-10,bar,Math.Max(0,(60+dbfs)/60));
    }

    static readonly SW meterTime=SW.StartNew();
    static long lastLevel=-1000,lastSound=-1000;
    static string level="--",high="--";
    static readonly double[] barLevel=new double[2];
    static readonly double[] lastSignal=new double[2];
    static double lastBars=-1;
    static void AudioBars(Graphics target,double now){
        double dt=lastBars<0?0.016:Math.Min(0.05,now-lastBars);
        lastBars=now;
        for(int i=0;i<2;i++){
            double sample=i==0?left:right;
            double goal=Math.Min(1,Math.Max(0,1+Math.Log10(Math.Max(0.00001,sample))/3));
            if(goal>0)lastSignal[i]=now;
            else if(now-lastSignal[i]<0.095)goal=barLevel[i];
            double tau=goal>barLevel[i]?0.035:0.185;
            barLevel[i]+=(goal-barLevel[i])*(1-Math.Exp(-dt/tau));
            int pixels=(int)Math.Round((w-20)*barLevel[i]);
            int y=(Portrait?43:16)+i*(Portrait?21:10);
            target.FillRectangle(Brushes.DarkSlateGray,14,y+3,w-20,5);
            if(pixels>0)target.FillRectangle(i==0?Brushes.Turquoise:Brushes.Gold,14,y+3,pixels,5);
        }
    }
    static void AudioPage(){
        long now=meterTime.ElapsedMilliseconds;
        float value=peak;
        if(value>=.00001f)lastSound=now;
        if(now-lastLevel>=200){
            if(value>=.00001f)level=(20*Math.Log10(value)).ToString("0.0");
            else if(now-lastSound>=650)level=value<0?"--":"-inf";
            high=hold<.00001?"--":(20*Math.Log10(hold)).ToString("0.0");
            lastLevel=now;
        }
        int size=w==60?8:11,baseline=Portrait?14:1;
        int unit=(int)Math.Ceiling(size*.55);
        int suffix=w/2+unit;
        Text(level,suffix-3-unit*level.Length,baseline,size,cyan);
        Text("dBFS",suffix,baseline,size,cyan);
        Text("L",4,Portrait?43:16,9,Color.White);
        Text("R",4,Portrait?64:26,9,Color.White);
        int y=Portrait?85:36;
        Fit("Пик "+high,-1,y,w-4,9,gold);
        if(h>=80)Fit(Sensor(7),-1,y+14,w-6,9,Color.White);
    }
    [System.Runtime.InteropServices.DllImport("user32.dll")]static extern bool SetProcessDPIAware();
    [System.Runtime.InteropServices.DllImport("gdi32.dll")]static extern bool StretchBlt(IntPtr dest,int x,int y,int width,int height,IntPtr source,int sx,int sy,int sw,int sh,uint rop);
    [System.Runtime.InteropServices.DllImport("gdi32.dll")]static extern int SetStretchBltMode(IntPtr dc,int mode);
    static void Mirror(bool second){
        var monitor=second?Forms.Screen.AllScreens.FirstOrDefault(x=>!x.Primary):Forms.Screen.PrimaryScreen;
        if(monitor==null){Text("Нет экрана",-1,h/2-7,10,gold);return;}
        var bounds=monitor.Bounds;
        double ratio=Math.Min((double)w/bounds.Width,(double)h/bounds.Height);
        int a=(int)(bounds.Width*ratio),b=(int)(bounds.Height*ratio);
        var src=GetDC(IntPtr.Zero);
        if(src==IntPtr.Zero)return;
        try{
            var dst=g.GetHdc();
            try{
                SetStretchBltMode(dst,3);
                StretchBlt(dst,(w-a)/2,(h-b)/2,a,b,src,bounds.X,bounds.Y,bounds.Width,bounds.Height,0x00CC0020);
            }finally{g.ReleaseHdc(dst);}
        }finally{ReleaseDC(IntPtr.Zero,src);}
    }
    static void Decorate(Bitmap output,string effect,double elapsedSeconds,int speedPercent=100){
        if(effect=="Off")return;
        double t=elapsedSeconds*(Math.Max(25,Math.Min(300,speedPercent))/100.0);
        if(effect=="Rain"){
            for(int side=0;side<2;side++){
                int x=side==0?0:w-1;
                double phase=t*(side==0?22:31)+side*h/2.0;
                int head=(int)(phase%h);
                for(int i=0;i<7;i++){
                    int level=220-26*i;
                    output.SetPixel(x,(head+h-i)%h,Color.FromArgb(level,level,level));
                }
            }
            return;
        }
        if(effect=="Comet"){
            int head=(int)(t*45%w);
            for(int i=0;i<13;i++){
                int level=240-16*i;
                output.SetPixel((head+w-i)%w,0,Color.FromArgb(level,level,level));
                output.SetPixel(w-1-(head+w-i)%w,h-1,Color.FromArgb(level,level,level));
            }
            return;
        }
        if(effect=="Pulse"){
            int level=(int)(50+185*(.5+.5*Math.Sin(t*4)));
            Color light=Color.FromArgb(level,level,level);
            for(int i=0;i<6;i++){
                output.SetPixel(i,0,light);
                output.SetPixel(w-1-i,h-1,light);
                output.SetPixel(0,i,light);
                output.SetPixel(w-1,h-1-i,light);
            }
            return;
        }
        int y=h-(Portrait?26:14);
        if(effect=="Orbit"){
            int length=2*(w+h-2);
            for(int i=0;i<length;i++){
                int j=i%(w+h-2);
                int x=Math.Min(j,w-1),py=Math.Max(0,j-w+1);
                if(i>=w+h-2){x=w-1-x;py=h-1-py;}
                double trail=((t/6%1)*length-i+length)%length;
                double glow=Math.Max(0,1-trail/34);
                double phase=2*Math.PI*i/length;
                double brightness=.24+.76*glow;
                output.SetPixel(x,py,Color.FromArgb((int)(brightness*(133+121*Math.Cos(phase))),(int)(brightness*(133+121*Math.Cos(phase-2.094))),(int)(brightness*(133+121*Math.Cos(phase+2.094)))));
            }
        }else if(effect=="Pixel"){
            for(int i=0;i<5;i++)output.SetPixel(((int)(t*28)+w-i)%w,y,Color.FromArgb(30,240-40*i,240-40*i));
        }else{
            int x=2+(int)((w-11)*(.5+.5*Math.Sin(t*1.8)));
            y-=2+(int)(3*Math.Abs(Math.Sin(t*4)));
            using(var brush=Graphics.FromImage(output)){
                brush.FillRectangle(Brushes.SpringGreen,x,y,7,3);
                brush.FillRectangle(Brushes.SpringGreen,x+1,y-1,5,1);
                brush.FillRectangle(Brushes.Black,x+2,y,1,1);
                brush.FillRectangle(Brushes.Black,x+5,y,1,1);
            }
        }
    }
}
