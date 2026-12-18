using System;
using System.Drawing;

partial class Screen {
    // Live row is separate from the eight history slices. No durable audio storage.
    const int TerrainRows=8, TerrainBands=24;
    static readonly float[,] terrainHistory=new float[TerrainRows,TerrainBands];
    static readonly PointF[,] terrainMesh=new PointF[TerrainRows+1,TerrainBands];
    static readonly Color[,] terrainColor=new Color[TerrainRows+1,3];
    static int terrainHead=-1, terrainCount, terrainBands;
    static double terrainLast=-1, terrainPhase, terrainTime;

    static void ResetSpectrumTerrain() {
        terrainHead=-1;
        terrainCount=0;
        terrainBands=0;
        terrainLast=-1;
        terrainPhase=terrainTime=0;
        Array.Clear(terrainHistory,0,terrainHistory.Length);
    }

    static float TerrainLevel(float value) {
        return float.IsNaN(value)||float.IsInfinity(value)?0:Math.Max(0,Math.Min(1,value));
    }

    static void TerrainSample(float[] bands, int count, double now, double speed) {
        if (terrainBands!=count || now<terrainLast) ResetSpectrumTerrain();
        double dt=terrainLast<0?0:Math.Min(.28,now-terrainLast);
        terrainBands=count;
        terrainLast=now;
        terrainTime+=dt*speed;
        terrainPhase+=dt*speed;
        const double interval=.13;
        if (terrainHead<0 || terrainPhase>=interval) {
            terrainPhase%=interval;
            terrainHead=(terrainHead+1)%TerrainRows;
            terrainCount=Math.Min(TerrainRows,terrainCount+1);
            for(int i=0;i<count;i++) terrainHistory[terrainHead,i]=TerrainLevel(bands[i]);
        }
    }

    static Color TerrainBlend(Color a, Color b, double t) {
        t=Math.Max(0,Math.Min(1,t));
        return Color.FromArgb((int)(a.R+(b.R-a.R)*t),(int)(a.G+(b.G-a.G)*t),(int)(a.B+(b.B-a.B)*t));
    }

    static PointF TerrainProject(double band,double depth,double height,double bass,double mids,double t) {
        double visibleHeight=h-15;
        double scale=1/(1+1.10*depth);
        double lateral=Math.Sin(t*.82)*.056+Math.Sin(t*1.63)*.025*mids;
        double turn=band*lateral;
        double x=w*.5+((band*.42+depth*lateral*.84)*scale)*w;
        double down=.91-depth*.59;
        double relief=height*(.405+.034*bass)*scale;
        double y=14+visibleHeight*(down-relief+turn*(.76-depth*.36));
        return new PointF((float)x,(float)y);
    }

    static void DrawSpectrumTerrain(float[] bands,float bass,float mids,float treble,
        double elapsedSeconds,int motionSpeed,Color[] colors) {
        int count=bands==null?0:Math.Min(TerrainBands,bands.Length);
        if(count<2)return;
        double now=double.IsNaN(elapsedSeconds)||double.IsInfinity(elapsedSeconds)?0:Math.Max(0,elapsedSeconds);
        double tempo=Math.Max(25,Math.Min(300,motionSpeed))/100.0;
        TerrainSample(bands,count,now,tempo);
        Text(w<90?"РЕЛЬЕФ":"СПЕКТРАЛЬНЫЙ РЕЛЬЕФ",-1,2,9,colors[1]);
        double lo=TerrainLevel(bass), mid=TerrainLevel(mids), hi=TerrainLevel(treble);
        Color accent=colors[0], bg=colors[3], neutral=colors[2];
        for(int row=0;row<=terrainCount;row++) {
            double depth=row==0?0:(row-1+terrainPhase/.13)/TerrainRows;
            double visible=Math.Max(0,1-depth*depth);
            double strength=row==0?.92:.25+.51*visible;
            if(row==TerrainRows) strength*=1-terrainPhase/.13;
            terrainColor[row,0]=TerrainBlend(bg,TerrainBlend(accent,colors[1],.17+.18*lo),strength);
            terrainColor[row,1]=TerrainBlend(bg,TerrainBlend(accent,neutral,.48+.16*mid),strength*.87);
            terrainColor[row,2]=TerrainBlend(bg,TerrainBlend(neutral,colors[1],.19+.32*hi),strength*.81);
            int history=(terrainHead-row+1+TerrainRows)%TerrainRows;
            for(int i=0;i<count;i++){
                float value=row==0?TerrainLevel(bands[i]):terrainHistory[history,i];
                double ratio=2.0*i/(count-1)-1;
                terrainMesh[row,i]=TerrainProject(ratio,depth,value,lo,mid,terrainTime);
            }
        }

        using(var pen=new Pen(accent)) {
            for(int row=terrainCount;row>=0;row--) {
                for(int i=0;i<count-1;i++) {
                    int group=(3*i)/(count-1);
                    pen.Color=terrainColor[row,group];
                    g.DrawLine(pen,terrainMesh[row,i],terrainMesh[row,i+1]);
                }
                if(row==0)continue;
                // A sparse longitudinal grid remains readable even on a 60px-wide screen.
                int step=count>16?3:count>9?2:1;
                for(int i=0;i<count;i++) {
                    if(i!=count-1&&i%step!=0)continue;
                    int group=Math.Min(2,3*i/count);
                    pen.Color=TerrainBlend(bg,terrainColor[row,group],row==1?.65:.52);
                    g.DrawLine(pen,terrainMesh[row,i],terrainMesh[row-1,i]);
                }
            }
        }
    }
}
