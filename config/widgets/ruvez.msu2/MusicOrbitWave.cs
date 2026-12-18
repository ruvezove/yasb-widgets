using System;
using System.Drawing;

partial class Screen {
    struct OrbitWaveVertex {
        public PointF Point;
        public double Z;
        public OrbitWaveVertex(PointF point, double z) { Point = point; Z = z; }
    }
    const int OrbitSegments = 42, WaveX = 14, WaveZ = 11;
    static readonly OrbitWaveVertex[,] OrbitPaths = new OrbitWaveVertex[3, OrbitSegments + 1];
    static readonly OrbitWaveVertex[,] WaveGrid = new OrbitWaveVertex[WaveX, WaveZ];
    static readonly Color[] OrbitTints = new Color[3];
    static Color OrbitWaveBlend(Color a, Color b, double mix) {
        double t = OrbitWaveClamp(mix);
        return Color.FromArgb((int)(a.R + (b.R-a.R)*t), (int)(a.G + (b.G-a.G)*t), (int)(a.B+(b.B-a.B)*t));
    }
    static double OrbitWaveClamp(double n) { return Double.IsNaN(n) ? 0 : Math.Max(0, Math.Min(1,n)); }
    static OrbitWaveVertex OrbitWaveProject(double x,double y,double z,double cx,double cy,double focal) {
        double scale=focal/(3.55+z);
        return new OrbitWaveVertex(new PointF((float)(cx+x*scale),(float)(cy+y*scale)),z);
    }
    static void DrawMusicOrbitWave(string scene,float bass,float mids,float treble,float volume,
        double elapsedSeconds,int motionSpeed,Color[] colors) {
        if(scene!="Orbits" && scene!="Wavefield")return;
        double low=OrbitWaveClamp(bass), mid=Math.Sqrt(OrbitWaveClamp(mids));
        double high=Math.Sqrt(OrbitWaveClamp(treble)), intensity=Math.Sqrt(OrbitWaveClamp(volume));
        double t=(Double.IsNaN(elapsedSeconds)||Double.IsInfinity(elapsedSeconds)?0:elapsedSeconds)*
            Math.Max(0,Math.Min(300,motionSpeed))/100.0;
        Text(scene=="Orbits" ? "ОРБИТЫ" : "ВОЛНА",-1,3,9,colors[1]);
        double cx=(w-1)*.5,cy=(h+10)*.5, size=Math.Min(w-12,h-20);
        if(scene=="Orbits") DrawOrbitPaths(cx,cy,size,low,mid,high,intensity,t,colors);
        else DrawWaveGrid(cx,cy,size,low,mid,high,intensity,t,colors);
    }

    static void DrawOrbitPaths(double cx,double cy,double size,double low,double mid,double high,double intensity,double t,Color[] p) {
        double radiusBase=.87+low*.16, focal=size*1.28;
        for(int ring=0;ring<3;ring++) {
            double pitch=.62 + ring*.29 + Math.Sin(t*.83+ring)*(.15+mid*.20);
            double yaw=t*(.47+ring*.09)+ring*1.16;
            double cp=Math.Cos(pitch),sp=Math.Sin(pitch),ca=Math.Cos(yaw),sa=Math.Sin(yaw);
            double radius=radiusBase + ring*.09 + (ring==1?mid:high)*.10;
            OrbitTints[ring]=ring==0?p[0]:ring==1?OrbitWaveBlend(p[2],p[0],.40+mid*.30):OrbitWaveBlend(p[0],p[1],.32+high*.36);
            for(int i=0;i<=OrbitSegments;i++) {
                double a=i*Math.PI*2/OrbitSegments, x=radius*Math.Cos(a),y=radius*Math.Sin(a);
                OrbitPaths[ring,i]=OrbitWaveProject(x*ca-y*cp*sa,x*sa+y*cp*ca,y*sp,cx,cy,focal);
            }
        }
        using(var pen=new Pen(p[0])) using(var brush=new SolidBrush(p[0])){
            for(int pass=0;pass<2;pass++){
                if(pass==1) {
                    double r=size*(.085+.038*low+.018*intensity);
                    for(int ring=3;ring>0;ring--){
                        float a=(float)(r*(.53+ring*.22));
                        brush.Color=OrbitWaveBlend(p[3],ring==1?p[1]:p[0],(.25+low*.42)*(4-ring)/3.0);
                        g.FillEllipse(brush,(float)cx-a,(float)cy-a,2*a,2*a);
                    }
                }
                for(int ring=0;ring<3;ring++) {
                    for(int i=0;i<OrbitSegments;i++) {
                        var a=OrbitPaths[ring,i];var b=OrbitPaths[ring,i+1];
                        double near=-(a.Z+b.Z)*.5;
                        if((near>=0)!=(pass==1))continue;
                        double shimmer=.60+.20*Math.Sin(i*.28-t*2.4+ring);
                        pen.Color=OrbitWaveBlend(p[3],OrbitTints[ring],
                            pass==0 ? .22+intensity*.20+shimmer*.15 : .53+intensity*.18+shimmer*.17);
                        g.DrawLine(pen,a.Point,b.Point);
                    }
                    for(int star=0;star<1+(int)(high*4.5);star++){
                        double index=(t*(10+ring*4)+ring*7+star*11)%OrbitSegments;
                        if(index<0) index+=OrbitSegments;
                        int i=(int)index; double q=index-i;
                        var a=OrbitPaths[ring,i];var b=OrbitPaths[ring,i+1];
                        double z=a.Z+(b.Z-a.Z)*q;
                        if((z<=0)!=(pass==1))continue;
                        float x=a.Point.X+(b.Point.X-a.Point.X)*(float)q;
                        float y=a.Point.Y+(b.Point.Y-a.Point.Y)*(float)q;
                        brush.Color=OrbitWaveBlend(p[3],p[1],pass==0?.43:.75+high*.24);
                        g.FillRectangle(brush,x,y,pass==0?1:2,pass==0?1:2);
                        if(pass==1 && high>.55) {
                            pen.Color=OrbitWaveBlend(p[3],OrbitTints[ring],.59+high*.38);
                            g.DrawLine(pen,x-1,y,x+2,y);
                            g.DrawLine(pen,x,y-1,x,y+2);
                        }
                    }
                }
            }
        }
    }

    static void DrawWaveGrid(double cx,double cy,double size,double low,double mid,double high,double intensity,double t,Color[] p) {
        double yaw=Math.Sin(t*.61)*(.24+mid*.20);
        double sy=Math.Sin(yaw),ca=Math.Cos(yaw);
        double tilt=.48+.12*Math.Cos(t*.74)+mid*.13;
        double st=Math.Sin(tilt),ct=Math.Cos(tilt);
        double focal=size*1.30;
        for(int zi=0;zi<WaveZ;zi++) {
            double z=(zi/(double)(WaveZ-1)-.5)*2.10;
            for(int xi=0;xi<WaveX;xi++){
                double x=(xi/(double)(WaveX-1)-.5)*2.30;
                double wave=Math.Sin(x*2.7-t*1.7+z*.76)*(.18+low*.29);
                wave+=Math.Cos(z*3.27+t*1.34+x*.91)*(.075+mid*.17);
                wave+=Math.Sin((x+z)*7.1-t*2.29)*high*.086;
                double xx=x*ca-z*sy, zz=x*sy+z*ca;
                WaveGrid[xi,zi]=OrbitWaveProject(xx,zz*st-wave*ct,zz*ct+wave*st,cx,cy,focal);
            }
        }
        using(var pen=new Pen(p[0])) using(var brush=new SolidBrush(p[1])) {
            for(int zi=WaveZ-1;zi>=0;zi--){
                var tint=OrbitWaveBlend(p[2],p[0],.25+.67*(1-zi/(double)(WaveZ-1)));
                for(int xi=0;xi<WaveX;xi++) {
                    var a=WaveGrid[xi,zi];
                    double fog=.32+.50*OrbitWaveClamp((1.25-a.Z)/2.5);
                    pen.Color=OrbitWaveBlend(p[3],tint,fog*(.60+intensity*.25));
                    if(xi>0 && (zi%2==0||zi==WaveZ-1))g.DrawLine(pen,WaveGrid[xi-1,zi].Point,a.Point);
                    if(zi<WaveZ-1 && (xi%3==0||xi==WaveX-1))g.DrawLine(pen,WaveGrid[xi,zi+1].Point,a.Point);
                    if((xi+zi)%3==0 || high>.47) {
                        brush.Color=OrbitWaveBlend(p[3],OrbitWaveBlend(tint,p[1],.25+high*.23),fog+.13);
                        float dot=(a.Z<-.46 && high>.49)?2:1;
                        g.FillRectangle(brush,a.Point.X,a.Point.Y,dot,dot);
                    }
                }
            }
        }
    }
}
