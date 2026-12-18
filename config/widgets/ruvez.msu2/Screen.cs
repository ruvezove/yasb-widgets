using System;
using System.Drawing;
using System.Drawing.Text;
using System.Drawing.Drawing2D;
using System.IO;
using System.IO.Ports;
using System.Threading;
using System.Runtime.InteropServices;
using System.Net.NetworkInformation;
using Microsoft.Win32;
using System.Linq;

partial class Screen {
    [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out long idle,out long kernel,out long user);
    [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx([In,Out] ulong[] data);
    static int w,h,turns;
    static bool Portrait { get { return w<h; } }
    static void Configure(int width,int rotation){
        turns=rotation&3;
        int height=width==160?80:60;
        w=turns%2==0?width:height;
        h=turns%2==0?height:width;
    }
    static Graphics g;
    static Color cyan=Color.FromArgb(60,224,230), gold=Color.FromArgb(255,185,75);
    static void Text(string s,int x,int y,int size,Color color) {
        using(var f=new Font("Consolas",size,FontStyle.Bold,GraphicsUnit.Pixel))
        using(var b=new SolidBrush(color)) {
            if(x==-2)x=w-5-(int)g.MeasureString(s,f,500,StringFormat.GenericTypographic).Width;
            if(x==-1)x=(w-(int)g.MeasureString(s,f,500,StringFormat.GenericTypographic).Width)/2;
            g.DrawString(s,f,b,x,y,StringFormat.GenericTypographic);
        }
    }
    static DriveInfo[] Drives(){
        return DriveInfo.GetDrives().Where(d=>(d.DriveType==DriveType.Fixed||d.DriveType==DriveType.Removable)&&d.IsReady&&d.TotalSize>0).ToArray();
    }
    static long[] Net(){
        long up=0,down=0;
        foreach(var n in NetworkInterface.GetAllNetworkInterfaces()){
            if(n.OperationalStatus!=OperationalStatus.Up||n.NetworkInterfaceType==NetworkInterfaceType.Loopback)continue;
            var t=n.GetIPv4Statistics();up+=t.BytesSent;down+=t.BytesReceived;
        }
        return new long[]{down,up};
    }
    static long lastSensors,idle,kernel,user,netTime;
    static long[] counters;
    static void Prime(string mode){
        if(mode.StartsWith("System")||mode=="Polling"||mode=="Cycle")GetSystemTimes(out idle,out kernel,out user);
        if(mode.StartsWith("Network")||mode=="Cycle"){
            counters=Net();
            netTime=System.Diagnostics.Stopwatch.GetTimestamp();
        }
    }
    static void Draw(string mode,string file) {
        g.Clear(Color.FromArgb(8,13,22));
        g.TextRenderingHint=TextRenderingHint.SingleBitPerPixelGridFit;
        g.SmoothingMode=SmoothingMode.None;
        if(DateTime.UtcNow.Ticks-lastSensors>2500000){
            sensors=Local("msu-data.txt",12).Split('|');
            lastSensors=DateTime.UtcNow.Ticks;
        }
        musicActive=mode=="Music";
        bool info=!musicActive&&mode!="Photo"&&mode!="Display"&&mode!="Bypass";
        if(info){g.Clear(Color.Black);g.TextRenderingHint=TextRenderingHint.AntiAliasGridFit;}
        if(mode=="Disks"){
            var disks=Drives();
            int start=(int)(DateTime.UtcNow.Ticks/100000000 % Math.Max(1,(disks.Length+2)/3))*3;
            InfoDisks(disks,start);
        }else if(mode.StartsWith("Clock"))TimePage(mode=="Clock & AI");
        else if(mode.StartsWith("Network"))NetworkPage(mode=="Network & Stat");
        else if(mode=="Music")AudioPage();
        else if(mode=="Micro")InfoMicro(microphonePeak);
        else if(mode=="Display"||mode=="Bypass"){Mirror(mode=="Display");return;}
        else if(mode=="Photo"){
            using(var img=Image.FromFile(file)){
                g.InterpolationMode=InterpolationMode.NearestNeighbor;
                g.PixelOffsetMode=PixelOffsetMode.Half;
                double scale=Math.Min((double)w/img.Width,(double)h/img.Height);
                int a=Math.Max(1,(int)Math.Round(img.Width*scale)),b=Math.Max(1,(int)Math.Round(img.Height*scale));
                g.DrawImage(img,new Rectangle((w-a)/2,(h-b)/2,a,b),0,0,img.Width,img.Height,GraphicsUnit.Pixel);
            }
        }else Stats(mode);
        if(info)return;
        Color signature=mode=="Photo"?Color.White:Color.FromArgb(155,177,198);
        if(Portrait){
            Text("Ruve Zove",-1,h-23,9,signature);
            Text("& RZ",-1,h-12,9,signature);
        }else Text("Ruve Zove & RZ",-1,h-12,9,signature);
    }
    static void Connect(SerialPort s){
        s.DiscardInBuffer();
        byte[] hello={0,77,83,78,67,78};
        s.Write(hello,0,6);Thread.Sleep(260);
        string response=s.ReadExisting();
        if(!response.Contains("MSNCN")&&!response.Contains("MSN01"))throw new IOException("No MSU reply");
    }
    static void Send(SerialPort s,byte[] data){
        s.DiscardInBuffer();
        byte[] init={2,0,0,(byte)startX,0,(byte)startY,2,1,0,(byte)regionW,0,(byte)regionH,2,3,7,0,0,0};
        s.Write(init,0,18);
        int last=-1;
        var sw=System.Diagnostics.Stopwatch.StartNew();
        while(true){
            if(sw.ElapsedMilliseconds>1800)throw new IOException("No display response");
            int v=s.ReadByte(); if(last==2&&v==3)break;last=v;
        }
        s.Write(data,0,wireLength);
    }
    static byte[] previousPixels;
    static int startX,startY,regionW,regionH;
    static byte[] wire,raw;
    static int wireLength;
    static readonly byte[] packet = new byte[390];
    static byte[] Encode(Bitmap bmp,bool partial=false){
        int w=bmp.Width,h=bmp.Height;
        if(raw==null||raw.Length!=w*h*4){raw=new byte[w*h*4];previousPixels=null;}
        var bits=bmp.LockBits(new Rectangle(0,0,w,h),System.Drawing.Imaging.ImageLockMode.ReadOnly,System.Drawing.Imaging.PixelFormat.Format32bppArgb);
        try{Marshal.Copy(bits.Scan0,raw,0,raw.Length);}finally{bmp.UnlockBits(bits);}
        startX=startY=0;
        regionW=w;regionH=h;
        if(partial && previousPixels!=null){
            int x1=w,x2=-1,y1=h,y2=-1;
            for(int y=0;y<h;y++)for(int x=0;x<w;x++){
                int offset=(y*w+x)*4;
                if(raw[offset]==previousPixels[offset]&&raw[offset+1]==previousPixels[offset+1]&&raw[offset+2]==previousPixels[offset+2])continue;
                if(x<x1)x1=x;if(x>x2)x2=x;if(y<y1)y1=y;if(y>y2)y2=y;
            }
            if(x2<0){x1=y1=x2=y2=0;}
            startX=x1&~1;startY=y1;
            regionW=(x2|1)-startX+1;regionH=y2-y1+1;
        }
        if(previousPixels==null)previousPixels=new byte[raw.Length];
        Buffer.BlockCopy(raw,0,previousPixels,0,raw.Length);
        int pixels=regionW*regionH;
        wireLength=((pixels+127)/128)*390;
        if(wire==null||wire.Length<wireLength)wire=new byte[((w*h+127)/128)*390];
        byte[] data=wire;
        Array.Clear(packet,0,packet.Length);
        for(int i=0;i<64;i++){packet[i*6]=4;packet[i*6+1]=(byte)i;}
        packet[384]=2;packet[385]=3;packet[386]=8;
        for(int pos=0;pos<pixels;pos+=128){
            int n=Math.Min(128,pixels-pos);
            for(int i=0;i<n;i++){
                int px=((startY+(pos+i)/regionW)*w+startX+(pos+i)%regionW)*4;
                int j=i/2*6+2+i%2*2;
                packet[j]=(byte)((raw[px+2]&248)|(raw[px+1]>>5));
                packet[j+1]=(byte)(((raw[px+1]&28)<<3)|(raw[px]>>3));
            }
            packet[387]=(byte)(n*2>>8);packet[388]=(byte)(n*2);
            Buffer.BlockCopy(packet,0,data,pos/128*390,390);
        }
        return data;
    }
    sealed class PreviewWriter : IDisposable {
        readonly string path, revision, watch;
        readonly object gate=new object();
        Bitmap pending;
        Thread worker;
        bool busy,stopping;
        long next, nextWatchCheck, lastOffer;
        int slot, pendingSlot;
        bool live;
        public PreviewWriter(string path){
            this.path=path;
            revision=Path.Combine(Path.GetDirectoryName(path),"MSU2.preview-revision");
            watch=Path.Combine(Path.GetDirectoryName(path),"msu-preview-watch.txt");
        }
        public void Offer(Bitmap canvas,long ticks){
            long frequency=System.Diagnostics.Stopwatch.Frequency;
            if(ticks>=nextWatchCheck){
                nextWatchCheck=ticks+frequency/2;
                bool wasLive=live;
                try{
                    var age=DateTime.UtcNow-File.GetLastWriteTimeUtc(watch);
                    live=age.TotalSeconds>=0&&age.TotalSeconds<=2.5;
                }catch(IOException){live=false;}catch(UnauthorizedAccessException){live=false;}
                if(live!=wasLive&&next!=0)
                    next=lastOffer+(live?frequency*33/1000:frequency/2);
            }
            if(ticks<next)return;
            lock(gate){
                if(busy||stopping)return;
                pending=(Bitmap)canvas.Clone();
                slot=live?(slot+1)%4:0;
                pendingSlot=slot;
                busy=true;
                lastOffer=ticks;
                next=ticks+(live?frequency*33/1000:frequency/2);
                if(worker==null){
                    worker=new Thread(Write){IsBackground=true};
                    worker.Start();
                }
                Monitor.Pulse(gate);
            }
        }
        void Write(){
            while(true){
                Bitmap canvas;
                int frameSlot;
                lock(gate){
                    while(pending==null&&!stopping)Monitor.Wait(gate);
                    if(pending==null)return;
                    canvas=pending;
                    frameSlot=pendingSlot;
                    pending=null;
                }
                try{
                    string target=frameSlot==0?path:Path.Combine(Path.GetDirectoryName(path),"MSU2.preview-"+frameSlot+".png");
                    string temporary=target+".tmp";
                    using(canvas)
                    using(var stream=new FileStream(temporary,FileMode.Create,FileAccess.Write,FileShare.None))
                        canvas.Save(stream,System.Drawing.Imaging.ImageFormat.Png);
                    if(File.Exists(target))File.Replace(temporary,target,null);
                    else File.Move(temporary,target);
                    var record=System.Text.Encoding.ASCII.GetBytes(frameSlot+":"+Guid.NewGuid().ToString("N"));
                    // A fixed-size record can be shared with readers while the next PNG uses another slot.
                    using(var pointer=new FileStream(revision,FileMode.OpenOrCreate,FileAccess.Write,FileShare.ReadWrite|FileShare.Delete)){
                        pointer.Write(record,0,record.Length);
                        if(pointer.Length!=record.Length)pointer.SetLength(record.Length);
                    }
                }catch(IOException){}catch(UnauthorizedAccessException){}catch(ExternalException){}
                finally{lock(gate)busy=false;}
            }
        }
        public void Dispose(){
            lock(gate){
                stopping=true;
                Monitor.Pulse(gate);
            }
            if(worker!=null)worker.Join(1000);
        }
    }
    static readonly string[] modes={"System","Disks","Network","Clock","Polling","Music","Visualiser","Micro","System & Temp","Network & Stat","Clock & AI","Photo","Cycle","Bypass","Display"};
    static readonly string[] effects={"Off","Orbit","Pixel","Slime","Rain","Comet","Pulse"};
    static string StopEventName(string token){
        if(token.Length<3||token.Length>40||token.Any(c=>!(c>='0'&&c<='9'||c>='a'&&c<='z')))
            throw new ArgumentException("Invalid display session");
        return @"Local\YASB.MSU2." + token;
    }
    static void SignalStop(string token){
        try{using(var stop=EventWaitHandle.OpenExisting(StopEventName(token)))stop.Set();}
        catch(WaitHandleCannotBeOpenedException){}
    }
    static int Number(string[] args,int index,int fallback){
        if(args.Length<=index)return fallback;
        int value;
        if(!int.TryParse(args[index],out value))throw new ArgumentException("Invalid numeric display option");
        return value;
    }
    static Color[] VisualiserPalette(string spec){
        if(string.IsNullOrEmpty(spec))return new[]{Color.White,Color.White,Color.Silver,Color.Black};
        var tokens=spec.Split(':');
        if(tokens.Length!=4)throw new ArgumentException("Invalid visualiser theme palette");
        var colors=new Color[4];
        for(int i=0;i<colors.Length;i++){
            int rgb;
            if(tokens[i].Length!=6 || !int.TryParse(tokens[i],System.Globalization.NumberStyles.HexNumber,
                System.Globalization.CultureInfo.InvariantCulture,out rgb))
                throw new ArgumentException("Invalid visualiser theme color");
            colors[i]=Color.FromArgb((rgb>>16)&255,(rgb>>8)&255,rgb&255);
        }
        return colors;
    }

    const string MsuInstancePrefix = @"USB\VID_1A86&PID_FE0C&MI_00\";
    static bool IsMsuInstance(string id) {
        return id != null && id.Length > MsuInstancePrefix.Length
            && id.StartsWith(MsuInstancePrefix, StringComparison.OrdinalIgnoreCase);
    }

    [StructLayout(LayoutKind.Sequential)]
    struct MsuDevInfo {
        public int Size;
        public Guid ClassGuid;
        public int DevInst;
        public IntPtr Reserved;
    }

    [DllImport("setupapi.dll",SetLastError=true,CharSet=CharSet.Unicode)]
    static extern IntPtr SetupDiGetClassDevs(ref Guid ClassGuid, string Enumerator, IntPtr HwndParent, uint Flags);
    [DllImport("setupapi.dll",SetLastError=true)]
    static extern bool SetupDiEnumDeviceInfo(IntPtr DeviceInfoSet, int MemberIndex, ref MsuDevInfo DeviceInfoData);
    [DllImport("setupapi.dll",SetLastError=true,CharSet=CharSet.Unicode)]
    static extern bool SetupDiGetDeviceInstanceId(IntPtr DeviceInfoSet, ref MsuDevInfo DeviceInfoData,
        System.Text.StringBuilder DeviceInstanceId, int DeviceInstanceIdSize, out int RequiredSize);
    [DllImport("setupapi.dll",SetLastError=true)]
    static extern bool SetupDiDestroyDeviceInfoList(IntPtr DeviceInfoSet);

    static string PresentMsuPort() {
        const uint DigcfPresent = 0x02;
        const int ErrorNoMoreItems = 259;
        Guid portClass = new Guid("4d36e978-e325-11ce-bfc1-08002be10318");
        IntPtr devices = SetupDiGetClassDevs(ref portClass, null, IntPtr.Zero, DigcfPresent);
        if (devices == new IntPtr(-1)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
        try {
            var ports = new System.Collections.Generic.HashSet<string>(SerialPort.GetPortNames(), StringComparer.OrdinalIgnoreCase);
            var id = new System.Text.StringBuilder(512);
            string found = null;
            for (int i=0;;i++) {
                var info = new MsuDevInfo {Size=Marshal.SizeOf(typeof(MsuDevInfo))};
                if (!SetupDiEnumDeviceInfo(devices, i, ref info)) {
                    int error=Marshal.GetLastWin32Error();
                    if (error==ErrorNoMoreItems) return found;
                    throw new System.ComponentModel.Win32Exception(error);
                }
                int required;
                if (!SetupDiGetDeviceInstanceId(devices,ref info,id,id.Capacity,out required) || !IsMsuInstance(id.ToString()))
                    continue;
                using (var key=Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Enum\"+id+@"\Device Parameters")) {
                    string port=key==null?null:key.GetValue("PortName") as string;
                    if (port!=null&&ports.Contains(port)) {
                        if (string.Equals(port,"COM7",StringComparison.OrdinalIgnoreCase)) return port;
                        if (found==null) found=port;
                    }
                }
            }
        } finally { SetupDiDestroyDeviceInfoList(devices); }
    }

    // Ordinary CLI runs retain their old limit. Widget-managed sessions own a parent handle instead.
    internal static bool ManagedStreamAllowed(long elapsedMs, bool managed) {
        return managed || elapsedMs < 1800000L;
    }

    internal static System.Diagnostics.Process OpenStreamingOwner() {
        using(var self=System.Diagnostics.Process.GetCurrentProcess())
        using(var entry=new System.Management.ManagementObject("Win32_Process.Handle='" + self.Id + "'")){
            entry.Get();
            int pid=Convert.ToInt32(entry["ParentProcessId"]);
            System.Diagnostics.Process parent;
            try{parent=System.Diagnostics.Process.GetProcessById(pid);}
            catch(ArgumentException){return null;}
            try{
                if(!parent.HasExited && parent.StartTime<=self.StartTime && parent.Handle!=IntPtr.Zero)
                    return parent;
            }catch(InvalidOperationException){
                // Parent exited before its handle could be acquired.
            }catch{
                parent.Dispose();
                throw;
            }
            parent.Dispose();
            return null;
        }
    }

    static int Main(string[] args){
        try{
            if(args.Length==2&&args[0]=="stop"){SignalStop(args[1]);return 0;}
            if(args.Length==1&&args[0]=="presence"){Console.WriteLine(PresentMsuPort() == null ? "missing" : "present");return 0;}
            if(args.Length<2||args.Length>13||!modes.Contains(args[0])||(args[1]!="160"&&args[1]!="180"))
                throw new ArgumentException("Invalid display mode or resolution");
            int rotation=Number(args,3,0);
            if(rotation<0||rotation>3)throw new ArgumentException("Invalid display rotation");
            int requestedFps=Number(args,4,1);
            int fps=requestedFps==0?0:Math.Max(1,Math.Min(300,requestedFps));
            int every=Math.Max(1,Math.Min(600,Number(args,5,1)));
            int seconds=Math.Max(2,Number(args,6,10));
            string fx=args.Length>7?args[7]:"Off";
            if(!effects.Contains(fx))throw new ArgumentException("Invalid display effect");
            int motionSpeed=Math.Max(25,Math.Min(300,Number(args,8,100)));
            string stopName=args.Length>9 ? StopEventName(args[9]) : null;
            var visualiserPalette=args[0]=="Visualiser"?VisualiserPalette(args.Length>10?args[10]:null):null;
            int requestedBands=Number(args,11,MusicSpectrumBandCount);
            int bandCount=requestedBands==0?MusicSpectrumBandCount:Math.Max(4,Math.Min(24,requestedBands));
            var visualiserBands=visualiserPalette==null?null:new float[bandCount];
            string musicScene=visualiserPalette==null?"Spectrum":ParseMusicScene(args.Length>12?args[12]:null);
            bool musicDepth=musicScene=="Tunnel"||musicScene=="Cube"||IsMusicRetroScene(musicScene)||IsSpatialScene(musicScene);
            bool musicWaveform=(musicDepth&&musicScene!="Terrain")||musicScene=="Scope";
            var waveformLow=musicWaveform?new float[MusicWaveformPointCount]:null;
            var waveformHigh=musicWaveform?new float[MusicWaveformPointCount]:null;
            float musicBassFrame=0, musicMids=0, musicTreble=0, bassPulseFrame=0;
            var bassPulse=musicDepth?new MusicBassPulse():null;
            string file=args.Length>2?args[2]:"";
            if(args[0]=="Photo"&&!File.Exists(file)){Console.WriteLine("Choose a photo");return 2;}
            Configure(args[1]=="160"?160:180,rotation);
            SetProcessDPIAware();
            using(var bmp=new Bitmap(w,h))
            using(var senderOwner=stopName==null ? null : OpenStreamingOwner()){
                if (stopName != null && senderOwner == null) { Console.WriteLine("Controller disconnected"); return 0; }

                string path=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"YASB","MSU2.png");
                Directory.CreateDirectory(Path.GetDirectoryName(path));

                string port=PresentMsuPort();
                if(port==null){Console.WriteLine("Disconnected");return 0;}
                using(var preview=new PreviewWriter(path))
                using(var stopSignal=stopName==null ? null : new EventWaitHandle(false,EventResetMode.ManualReset,stopName))
                using(var s=new SerialPort(port,115200)){
                    s.WriteTimeout=1200;s.ReadTimeout=1400;s.Open();Prime(args[0]);Connect(s);
                    long lastFull=-3000;
                    byte[] data=null;
                    string previous="";
                    string[] pages={"System","Disks","Network","Clock","Polling","Music","System & Temp","Clock & AI"};
                    if(args[0]=="Display" && System.Windows.Forms.Screen.AllScreens.Length==1 && Local("display-launch.txt",45)!="pending"){
                        var panels = System.Diagnostics.Process.GetProcessesByName("VirtualPanel");
                        foreach(var panel in panels)panel.Dispose();
                        if(panels.Length==0){
                            File.WriteAllText(Path.Combine(home,"display-launch.txt"),"pending");
                            try{
                                using(var owner=System.Diagnostics.Process.GetCurrentProcess()){
                                    var start=new System.Diagnostics.ProcessStartInfo(Path.Combine(AppDomain.CurrentDomain.BaseDirectory,"VirtualPanel.exe"),owner.Id.ToString()){
                                        UseShellExecute=true,Verb="runas",WindowStyle=System.Diagnostics.ProcessWindowStyle.Hidden
                                    };
                                    using(System.Diagnostics.Process.Start(start)){}
                                }
                            }catch(System.ComponentModel.Win32Exception){}
                        }
                    }
                    if(visualiserBands!=null)ConfigureMusicSpectrum(bandCount,args.Length>9?args[9]:"",musicWaveform,musicDepth);
                    StartSensors(args[0]);
                    LoadStats();
                    long next=0;
                    var watch=System.Diagnostics.Stopwatch.StartNew();
                    if(args[0]!="Display" && File.Exists(Path.Combine(home,"display-launch.txt")))File.Delete(Path.Combine(home,"display-launch.txt"));
                    int sincePoll=0,measured=0;
                    long stamp=0,lastClock=-1,lastMicrophoneFrame=-50,lastSpectrumFrame=-33,nextStopCheck=0;
                    bool spectrumActive=false;
                    bool preciseTimer=fps>10&&timeBeginPeriod(1)==0;
                    try{
                    for(int frame=0; ManagedStreamAllowed(watch.ElapsedMilliseconds, senderOwner != null); frame++){
                        if(watch.ElapsedMilliseconds>=nextStopCheck){
                            if ((senderOwner != null && senderOwner.HasExited) || (stopSignal != null && stopSignal.WaitOne(0))) break;
                            nextStopCheck=watch.ElapsedMilliseconds+25;
                        }
                        string mode=args[0]=="Cycle"?pages[(int)(watch.ElapsedMilliseconds/(seconds*1000L)%pages.Length)]:args[0];
                        bool mirror=mode=="Bypass"||mode=="Display";
                        bool visualiser=mode=="Visualiser";
                        bool changed;
                        if(visualiser){
                            long nowSpectrum=watch.ElapsedMilliseconds;
                            changed=false;
                            if(mode!=previous || nowSpectrum-lastSpectrumFrame>=33){
                                bool heard=musicWaveform?CopyMusicWaveform(waveformLow,waveformHigh,out musicBassFrame,out musicMids,out musicTreble):
                                    CopyMusicSpectrum(visualiserBands,out musicBassFrame,out musicMids,out musicTreble);
                                if(bassPulse!=null)bassPulseFrame=bassPulse.Update(musicBassFrame,heard,nowSpectrum/1000.0);
                                changed=mode!=previous || heard || spectrumActive;
                                lastSpectrumFrame=nowSpectrum;
                                spectrumActive=heard;
                            }
                        }else changed=mode!=previous || mirror || (mode=="Micro"
                            ? watch.ElapsedMilliseconds-lastMicrophoneFrame>=50
                            : mode!="Photo" && sincePoll>=every);
                        if(mode.StartsWith("Clock") && previous==mode && lastClock==DateTime.Now.Ticks/10000000)changed=false;
                        if(changed){
                            if(mode=="Micro")lastMicrophoneFrame=watch.ElapsedMilliseconds;
                            lastClock=DateTime.Now.Ticks/10000000;
                            sincePoll=0;
                            previous=mode;
                            using(g=Graphics.FromImage(bmp)){
                                if(visualiser){
                                    g.TextRenderingHint=TextRenderingHint.SingleBitPerPixelGridFit;
                                    g.SmoothingMode=SmoothingMode.None;
                                    int lowHz,highHz;
                                    GetMusicSpectrumSpan(out lowHz,out highHz);
                                    DrawMusicScene(musicScene,visualiserBands,waveformLow,waveformHigh,spectrumActive,
                                        visualiserPalette,lowHz,highHz,bassPulseFrame,watch.Elapsed.TotalSeconds,motionSpeed,musicMids,musicTreble);
                                }else Draw(mode,file);
                            }
                        }
                        bool animated=!mirror && !visualiser && fx!="Off" && mode!="Photo";
                        bool full=(fps>0&&fps<=10) || watch.ElapsedMilliseconds-lastFull>=2000;
                        if(full)lastFull=watch.ElapsedMilliseconds;
                        if(mode=="Music"||changed||animated||full||regionW>2||regionH>1){
                            using(var canvas=(Bitmap)bmp.Clone()){
                                if(mode=="Music")using(var target=Graphics.FromImage(canvas))AudioBars(target,watch.Elapsed.TotalSeconds);
                                if(animated)Decorate(canvas,fx,watch.Elapsed.TotalSeconds,motionSpeed);
                                if(!mirror && (mode=="Music"||animated||changed))
                                    preview.Offer(canvas,watch.ElapsedTicks);
                                if(turns != 0)canvas.RotateFlip((RotateFlipType)turns);
                                data=Encode(canvas,!full);
                            }
                        }
                        Send(s,data);
                        sincePoll++;
                        if(frame==0)Console.WriteLine("Connected on "+port);
                        long now=watch.ElapsedMilliseconds;
                        measured++;
                        if(now-stamp>=2000){
                            string fpsText=(measured*1000.0/(now-stamp)).ToString("0.0",System.Globalization.CultureInfo.InvariantCulture);
                            try{File.WriteAllText(Path.Combine(home,"msu-rate.txt"),fpsText);}catch(IOException){}
                            stamp=now;measured=0;
                        }
                        if(fps>0){
                            next+=(frame+1)*1000L/fps-frame*1000L/fps;
                            if(next<now-55)next=now;
                            if(next>now)Thread.Sleep((int)(next-now));
                        }
                    }
                    }finally{if(preciseTimer)timeEndPeriod(1);}
                }

            }
        }catch(UnauthorizedAccessException){Console.WriteLine("Port busy or file inaccessible");return 1;}
        catch(TimeoutException){Console.WriteLine("Display timed out");return 1;}
        catch(ArgumentException ex){Console.WriteLine(ex.Message);return 2;}
        catch(Exception ex){Console.WriteLine(ex.Message);return 1;}
        return 0;
    }

}
