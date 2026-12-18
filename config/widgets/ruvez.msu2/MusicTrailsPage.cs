using System;
using System.Drawing;

partial class Screen {
    static void DrawMusicTrails(string scene, float bass, float mids, float treble, float volume,
        double elapsed, int speed, Color[] colors) {
        double dt = elapsed * Math.Max(0, Math.Min(300, speed)) / 100.0;
        double low = RemixUnit(bass);
        double mid = Math.Sqrt(RemixUnit(mids)), high = Math.Sqrt(RemixUnit(treble));
        if (scene == "Spiral") {
            Text(w<88?"СПИРАЛЬ":"ПРИЗМАТИЧ. СПИРАЛЬ",-1,3,9,colors[1]);
            DrawPrismSpiral(low, mid, high, RemixUnit(volume), dt, colors);
        } else if (scene == "Shards") {
            Text(w<88?"ОСКОЛКИ":"ОСКОЛКИ СИГНАЛА",-1,3,9,colors[1]);
            DrawSignalShards(low, mid, high, RemixUnit(volume), dt, colors);
        }
    }

    static Color MusicTrailTint(Color[] colors, double offset, double strength) {
        double hue=colors[0].GetSaturation()<0.08?colors[2].GetHue():colors[0].GetHue();
        return RemixMix(colors[3],RemixMix(RemixHue(hue+offset),colors[0],0.28),strength);
    }

    static void DrawPrismSpiral(double bass, double mid, double high, double level, double time, Color[] colors) {
        const int steps=44;
        double max=Math.Min(w-10,h-17)*0.44;
        double centerX=(w-1)*0.5+Math.Sin(time*0.79)*Math.Min(8,w*0.1)*(0.31+0.60*mid);
        double centerY=(h+11)*0.5+Math.Cos(time*0.58)*Math.Min(5,h*0.08)*high;
        using(var pen=new Pen(colors[0])) {
            for(int arm=0;arm<3;arm++) {
                double angle=time*1.30+bass*0.27+arm*Math.PI*2/3;
                float x=(float)centerX,y=(float)centerY;
                for(int step=1;step<=steps;step++) {
                    double u=step/(double)steps;
                    double r=max*u*(0.74+0.14*bass+0.11*level);
                    double a=angle+u*(8.1+0.71*mid)+Math.Sin(u*9+time*1.56+arm)*high*0.11;
                    float nextX=(float)(centerX+r*Math.Cos(a)*1.04);
                    float nextY=(float)(centerY+r*Math.Sin(a)*0.86);
                    pen.Color=MusicTrailTint(colors,arm*88+u*51+13*Math.Sin(time*0.6),0.34+0.42*u+0.17*high);
                    g.DrawLine(pen,x,y,nextX,nextY);
                    if(step%11==0) {
                        pen.Color=MusicTrailTint(colors,arm*88+u*61+32,0.49+0.48*bass);
                        g.DrawLine(pen,nextX-1,nextY,nextX+1,nextY);
                    }
                    x=nextX;y=nextY;
                }
            }
        }
    }

    static void DrawSignalShards(double bass, double mid, double treble, double level, double time, Color[] colors) {
        bool upright=h>w;
        double length=(upright?h:w)-17, width=Math.Min(w-10,h-21);
        double switchX=(w-1)*0.5,switchY=(h+9)*0.5;
        using(var pen=new Pen(colors[0])) {
            for(int ray=0;ray<7;ray++) {
                double pathPhase=time*1.15+ray*1.27;
                double px=switchX,py=switchY;
                for(int point=0;point<=7;point++) {
                    double u=point/7.0;
                    double envelope=0.77+0.23*Math.Cos((u-0.5)*Math.PI);
                    double lineBias=(ray-3)*width*(0.073+0.019*level);
                    double flick=bass*Math.Sin(point*1.83+ray*0.52+time*2.1)*0.095;
                    double stagger=((point+ray)%2==0?1:-1)*(0.026+0.043*treble);
                    double bend=width*envelope*(Math.Sin(u*7.4+pathPhase)*(0.070+0.051*mid)+stagger+flick);
                    double axis=(u-0.5)*length*(0.91+bass*0.05);
                    double nx=upright?switchX+lineBias+bend:switchX+axis;
                    double ny=upright?switchY+axis*0.87:switchY+lineBias+bend;
                    if(point>0) {
                        pen.Color=MusicTrailTint(colors,ray*42+point*9+Math.Sin(time*0.63)*21,
                            0.37+0.32*Math.Sin(u*Math.PI)+0.24*treble);
                        g.DrawLine(pen,(float)px,(float)py,(float)nx,(float)ny);
                        if(point%3==0 && ray%2==0) {
                            pen.Color=MusicTrailTint(colors,ray*42+49,0.53+0.44*bass);
                            g.DrawLine(pen,(float)nx-1,(float)ny,(float)nx+1,(float)ny);
                        }
                    }
                    px=nx;py=ny;
                }
            }
        }
    }
}
