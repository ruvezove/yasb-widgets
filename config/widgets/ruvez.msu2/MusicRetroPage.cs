using System;
using System.Drawing;
using System.Drawing.Drawing2D;

partial class Screen {
    const int RetroStarCount = 44, RetroCurveCount = 34;
    static readonly double[] retroStarAngles = new double[RetroStarCount];
    static readonly double[] retroStarRadii = new double[RetroStarCount];
    static readonly double[] retroStarDepth = new double[RetroStarCount];
    static readonly PointF[] retroCurve = new PointF[RetroCurveCount];
    static bool retroStarsReady;

    static double RetroClamp(double value) {
        return Double.IsNaN(value) ? 0 : Math.Max(0, Math.Min(1, value));
    }

    static Color RetroMix(Color a, Color b, double amount) {
        double v = RetroClamp(amount);
        return Color.FromArgb((int)(a.R+(b.R-a.R)*v), (int)(a.G+(b.G-a.G)*v), (int)(a.B+(b.B-a.B)*v));
    }

    static void InitRetroStars() {
        if (retroStarsReady) return;
        retroStarsReady = true;
        var random = new Random(27187);
        for (int i=0; i<RetroStarCount; i++) {
            retroStarAngles[i] = random.NextDouble()*Math.PI*2;
            retroStarRadii[i] = 0.22+0.95*random.NextDouble();
            retroStarDepth[i] = random.NextDouble()*4.9;
        }
    }

    static void DrawMusicRetro(string scene, float bass, float mids, float treble, float volume,
                               double elapsedSeconds, int motionSpeed, Color[] colors) {
        if (colors == null || colors.Length < 4 || w < 8 || h < 18) return;
        if (scene != "Starflight" && scene != "Kaleidoscope" && scene != "Plasma") return;
        const int top=13;
        Color accent=colors[0], text=colors[1], secondary=colors[2], bg=colors[3];
        double low=RetroClamp(bass), mid=RetroClamp(mids), high=RetroClamp(treble), power=RetroClamp(volume);
        double time=Double.IsNaN(elapsedSeconds)||Double.IsInfinity(elapsedSeconds) ? 0 : Math.Max(0,elapsedSeconds);
        double speed=Math.Max(0,Math.Min(300,motionSpeed))/100.0;
        double tick=time*speed;
        string label=scene=="Kaleidoscope" ? (w<78?"КАЛЕЙДО":"КАЛЕЙДОСКОП") : scene=="Starflight" ? (w<88?"ЗВЁЗДЫ":"ПОЛЁТ СРЕДИ ЗВЁЗД") : "ПЛАЗМА";
        var saved=g.Save();
        try {
            g.SmoothingMode=SmoothingMode.None;
            using(var font=new Font(FontFamily.GenericMonospace,8,FontStyle.Bold,GraphicsUnit.Pixel))
            using(var brush=new SolidBrush(text))
            using(var center=new StringFormat{Alignment=StringAlignment.Center})
                g.DrawString(label,font,brush,new PointF(w*.5f,1),center);
            g.SetClip(new Rectangle(1,top,w-2,h-top-1),CombineMode.Intersect);
            float cx=(w-1)*.5f,cy=(h+top-1)*.5f;
            double radius=Math.Max(1,Math.Min(w-6,h-top-4)*.5);
            using(var pen=new Pen(accent)) {
                if(scene=="Starflight") DrawRetroStars(pen,cx,cy,radius,tick,low,high,power,accent,secondary,bg);
                else if(scene=="Kaleidoscope") DrawRetroKaleido(pen,cx,cy,radius,tick,low,mid,high,accent,secondary,bg);
                else DrawRetroPlasma(pen,cx,cy,radius,tick,low,mid,high,power,accent,secondary,bg);
            }
        } finally { g.Restore(saved); }
    }

    static void DrawRetroStars(Pen pen,float cx,float cy,double radius,double t,double bass,double high,double level,
                               Color accent,Color secondary,Color bg) {
        InitRetroStars();
        const double length=4.9, near=0.32;
        double travel=t*1.42;
        double orbit=t*0.22;
        float vx=cx+(float)(radius*Math.Sin(t*0.61)*0.19);
        float vy=cy+(float)(radius*Math.Cos(t*0.42)*0.09);
        for(int i=0;i<RetroStarCount;i++) {
            double phase=retroStarDepth[i]-travel;
            double z=near+phase-Math.Floor(phase/length)*length;
            double tail=z+0.09+0.58*bass+0.26*level;
            double a=retroStarAngles[i]+orbit;
            double radial=retroStarRadii[i]*radius*1.20;
            double x=Math.Cos(a)*radial*(w>h?1.40:0.91), y=Math.Sin(a)*radial*(h>w?1.45:0.84);
            float ox=vx+(float)(x/z),oy=vy+(float)(y/z);
            float tx=vx+(float)(x/tail),ty=vy+(float)(y/tail);
            if((ox<0&&tx<0)||(oy<13&&ty<13)||(ox>w&&tx>w)||(oy>h&&ty>h)) continue;
            Color color=(i%3==0)?secondary:accent;
            double light=0.28+(1-(z-near)/length)*(0.51+0.19*high);
            pen.Color=RetroMix(bg,color,light);
            pen.Width=1;
            if(Math.Abs(ox-tx)+Math.Abs(oy-ty)<1) g.DrawLine(pen,ox,oy,ox+1,oy);
            else g.DrawLine(pen,tx,ty,ox,oy);
            if(z<1.4&&i%4==0) {
                pen.Color=RetroMix(color,secondary,0.19*high);
                g.DrawLine(pen,ox,oy,ox+1,oy);
            }
        }
    }

    static PointF RetroPoint(float cx,float cy,double radius,double angle) {
        return new PointF(cx+(float)(radius*Math.Cos(angle)),cy+(float)(radius*Math.Sin(angle)));
    }

    static void DrawRetroKaleido(Pen pen,float cx,float cy,double radius,double t,double bass,double mid,double high,
                                 Color accent,Color secondary,Color bg) {
        const int wedges=8;
        const double angle=Math.PI*2/wedges;
        double rotation=t*0.42;
        double lowRadius=radius*(0.19+0.08*bass), ringRadius=radius*(0.54+0.11*mid);
        double longRadius=radius*(0.74+0.22*bass);
        double petals=0.15+0.05*Math.Sin(t*1.1)+0.15*mid;
        Color lattice=RetroMix(bg,secondary,0.47+0.30*mid);
        Color edges=RetroMix(bg,accent,0.65+0.29*high);
        Color sparks=RetroMix(secondary,accent,0.35+0.50*high);
        for(int wedge=0;wedge<wedges;wedge++) {
            double a=rotation+angle*wedge;
            PointF outer=RetroPoint(cx,cy,longRadius,a);
            PointF left=RetroPoint(cx,cy,ringRadius,a-petals);
            PointF right=RetroPoint(cx,cy,ringRadius,a+petals);
            PointF inner=RetroPoint(cx,cy,lowRadius,a);
            pen.Color=edges;
            g.DrawLine(pen,inner,left);g.DrawLine(pen,left,outer);
            g.DrawLine(pen,outer,right);g.DrawLine(pen,right,inner);
            pen.Color=lattice;
            g.DrawLine(pen,right,RetroPoint(cx,cy,ringRadius,a+angle-petals));
            g.DrawLine(pen,inner,RetroPoint(cx,cy,lowRadius,a+angle));
            if(high>0.06) {
                pen.Color=sparks;
                g.DrawLine(pen,RetroPoint(cx,cy,longRadius*(0.67+0.18*high),a),
                               RetroPoint(cx,cy,longRadius*(0.71+0.28*high),a));
            }
        }
    }

    static void DrawRetroPlasma(Pen pen,float cx,float cy,double radius,double t,double bass,double mid,double treble,double power,
                                Color accent,Color secondary,Color bg) {
        double spread=Math.Min((w-6)*0.5,radius*(w>h?1.94:1.0));
        double height=radius*(0.20+0.11*bass+0.08*mid);
        for(int band=-2;band<=2;band++) {
            double envelope=radius*(0.081+treble*0.03)*band;
            double bandPhase=band*0.58;
            for(int i=0;i<RetroCurveCount;i++) {
                double u=2.0*i/(RetroCurveCount-1)-1;
                double taper=0.30+0.70*(1-u*u);
                double y=height*(0.72*Math.Sin(u*3.2+t*0.66+bandPhase) +
                          0.35*Math.Sin(u*5.8-t*0.44+bandPhase*0.61));
                y+=radius*0.13*Math.Sin(t*0.74+u*1.9);
                retroCurve[i]=new PointF(cx+(float)(u*spread),cy+(float)((y+envelope)*taper));
            }
            Color hue=RetroMix(accent,secondary,(band+2)*0.25);
            bool core=band==0;
            pen.Width=core?4f:2f;
            pen.Color=RetroMix(bg,hue,(core?0.29:0.20)+0.19*power);
            g.DrawLines(pen,retroCurve);
            pen.Width=1;
            pen.Color=RetroMix(bg,hue,(core?0.70:0.45)+0.26*treble);
            g.DrawLines(pen,retroCurve);
        }
    }
}
