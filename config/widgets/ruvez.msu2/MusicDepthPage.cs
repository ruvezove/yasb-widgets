using System;
using System.Drawing;
using System.Drawing.Drawing2D;

partial class Screen {
    const int RemixSides = 8, RemixRings = 9;
    static readonly PointF[] remixRear = new PointF[RemixSides], remixFront = new PointF[RemixSides];
    static readonly PointF[] remixCube = new PointF[8];
    static readonly double[] remixCubeZ = new double[8];
    static readonly PointF[] remixFace = new PointF[4];
    static readonly int[] remixFaces = {0,2,3,1, 4,5,7,6, 0,1,5,4, 2,6,7,3, 0,4,6,2, 1,3,7,5};
    static readonly Color[] remixPalette = new Color[8];
    static int remixAccent, remixSecondary;
    static bool remixPaletteValid;
    static string remixScene;
    static double remixLast, remixTravel, remixSway, remixEnvelope, remixLastBeat;
    static double remixFlightVelocity;
    static int remixSide;
    static bool remixArmed;

    static uint tunnelRandom = unchecked((uint)Environment.TickCount) | 1u;
    static int tunnelDirection;
    static double tunnelClock, tunnelTurnStart, tunnelTurnDuration, tunnelTurnStrength;
    static double tunnelRollStart, tunnelRollDuration, tunnelRollBase, tunnelRollDelta, tunnelNextRoll;
    static int tunnelLastRollSign;

    static uint TunnelRandom() {
        tunnelRandom ^= tunnelRandom << 13;
        tunnelRandom ^= tunnelRandom >> 17;
        return tunnelRandom ^= tunnelRandom << 5;
    }

    static void ResetTunnelManeuvers() {
        tunnelDirection = -1;
        tunnelClock = tunnelRollBase = tunnelRollDelta = tunnelTurnStrength = 0;
        tunnelRollStart = tunnelTurnStart = -100;
        tunnelRollDuration = tunnelTurnDuration = 1;
        tunnelNextRoll = 3.7;
        tunnelLastRollSign = 0;
    }

    static double TunnelRoll(double now) {
        double t = RemixUnit((now-tunnelRollStart)/tunnelRollDuration);
        return tunnelRollBase + tunnelRollDelta*t*t*t*(10 + t*(-15 + 6*t));
    }

    static double TunnelTurn(double now) {
        double t = (now-tunnelTurnStart)/tunnelTurnDuration;
        if (t <= 0 || t >= 1) return 0;
        // Smooth onset and return, with the crest just past the attack.
        double u = t < .33 ? t/.33 : (1-t)/.67;
        return tunnelTurnStrength*u*u*(3-2*u);
    }

    static void TunnelManeuver(double now, double bass, double speed, bool beat) {
        tunnelClock = now;
        if (!beat || speed <= 0) return;
        if (now >= tunnelTurnStart+tunnelTurnDuration) {
            if (tunnelDirection < 0) tunnelDirection = (int)(TunnelRandom()%8);
            else tunnelDirection = (tunnelDirection+1+(int)(TunnelRandom()%7))%8;
            tunnelTurnStart = now;
            tunnelTurnDuration = Math.Max(.48,Math.Min(2.05,.90/Math.Sqrt(speed)));
            tunnelTurnStrength = .65 + .35*bass;
        }
        if (now >= tunnelNextRoll && bass >= .50 &&
            (TunnelRandom()%4==0 || now >= tunnelNextRoll+3.2)) {
            tunnelRollBase = TunnelRoll(now);
            int sign = (TunnelRandom() & 1)==0 ? -1 : 1;
            if (sign==tunnelLastRollSign && TunnelRandom()%3!=0) sign = -sign;
            tunnelLastRollSign = sign;
            tunnelRollStart = now;
            tunnelRollDuration = Math.Max(1.2,Math.Min(3.8,1.9/Math.Sqrt(speed)));
            tunnelRollDelta = sign*Math.PI;
            tunnelNextRoll = now+tunnelRollDuration+4.5+(TunnelRandom()%12)*.19;
        }
    }


    static void ResetMusicDepth() {
        ResetTunnelManeuvers();
        remixScene = null;
        remixLast = remixTravel = remixSway = remixEnvelope = 0;
        remixLastBeat = -10;
        remixFlightVelocity = 0;
        remixSide = 1;
        remixArmed = true;
    }

    static double RemixUnit(double v) {
        return Double.IsNaN(v) ? 0 : Math.Max(0, Math.Min(1, v));
    }

    static Color RemixMix(Color a, Color b, double v) {
        v = RemixUnit(v);
        return Color.FromArgb((int)(a.R + (b.R - a.R) * v),
                              (int)(a.G + (b.G - a.G) * v),
                              (int)(a.B + (b.B - a.B) * v));
    }

    static Color RemixHue(double hue) {
        hue = ((hue % 360) + 360) % 360 / 60;
        double x = 0.72 * (1 - Math.Abs(hue % 2 - 1));
        int a = 240, b = (int)(56 + 255 * x), c = 56;
        switch ((int)hue) {
            case 0: return Color.FromArgb(a,b,c);
            case 1: return Color.FromArgb(b,a,c);
            case 2: return Color.FromArgb(c,a,b);
            case 3: return Color.FromArgb(c,b,a);
            case 4: return Color.FromArgb(b,c,a);
            default: return Color.FromArgb(a,c,b);
        }
    }

    static void RemixColors(Color accent, Color secondary) {
        if (remixPaletteValid && remixAccent == accent.ToArgb() && remixSecondary == secondary.ToArgb()) return;
        remixPaletteValid = true;
        remixAccent = accent.ToArgb();
        remixSecondary = secondary.ToArgb();
        double hue = accent.GetSaturation() < 0.08f ? secondary.GetHue() : accent.GetHue();
        for (int i = 0; i < remixPalette.Length; i++) {
            Color wheel = RemixHue(hue + i * 45);
            remixPalette[i] = RemixMix(wheel, (i & 1) == 0 ? accent : secondary, 0.16);
        }
    }

    static PointF RemixProject(double x, double y, double z, float cx, float cy, double focal) {
        double scale = focal / Math.Max(0.25, z);
        return new PointF((float)(cx + x * scale), (float)(cy + y * scale));
    }

    static void RemixAdvance(string scene, double now, double bass, double speed) {
        if (scene != remixScene || now < remixLast || (scene != "Tunnel" && now - remixLast > 0.4)) {
            ResetMusicDepth();
            remixScene = scene;
            remixLast = now;
            remixFlightVelocity = 1.95 * speed;
            if (scene == "Tunnel") tunnelNextRoll = now+3.7;
        }
        double dt = Math.Max(0, now - remixLast);
        if (scene != "Tunnel") dt = Math.Min(0.10, dt);
        remixLast = now;
        if (bass < 0.28) remixArmed = true;
        bool attack = bass >= 0.42 && remixArmed && now - remixLastBeat >= 0.16;
        bool sustained = bass >= 0.33 && now - remixLastBeat >= 0.92;
        if (attack || sustained) {
            remixSide = -remixSide;
            remixLastBeat = now;
            remixEnvelope = Math.Max(remixEnvelope, 0.44 + 0.56 * bass);
            remixArmed = false;
        }
        remixEnvelope *= Math.Exp(-dt * 5.4);
        double target = remixSide * remixEnvelope;
        remixSway += (target - remixSway) * (1 - Math.Exp(-dt * 14));
        if (scene == "Tunnel") {
            TunnelManeuver(now,bass,speed,attack||sustained);
            // Integrate the smoothed velocity over the elapsed interval instead of adding a per-frame step.
            double targetSpeed = speed * (1.95 + 1.35 * remixEnvelope + 0.18 * bass);
            const double ease = 6.5;
            double gain = 1 - Math.Exp(-dt * ease);
            remixTravel += targetSpeed * dt + (remixFlightVelocity - targetSpeed) * gain / ease;
            remixFlightVelocity += (targetSpeed - remixFlightVelocity) * gain;
        } else remixTravel += dt * speed * (1.56 + 2.2 * remixEnvelope + 0.32 * bass);
    }

    static void DrawMusicDepth(string scene, float[] lows, float[] highs, float bass, float mids, float treble,
                               double elapsedSeconds, int motionSpeed, Color[] colors) {
        if ((scene != "Tunnel" && scene != "Cube") || colors == null || colors.Length < 4 || lows == null || highs == null) return;
        Color accent = colors[0], text = colors[1], secondary = colors[2], background = colors[3];
        double energy = 0, peak = 0;
        int count = Math.Min(lows.Length, highs.Length);
        for (int i = 0; i < count; i++) {
            double l = RemixUnit(Math.Abs(lows[i])), r = RemixUnit(Math.Abs(highs[i]));
            energy += (l*l + r*r) * 0.5;
            peak = Math.Max(peak, Math.Max(l,r));
        }
        double volume = count == 0 ? 0 : 0.76 * Math.Sqrt(energy/count) + 0.24 * peak;
        double low = RemixUnit(bass), mid = RemixUnit(mids), high = RemixUnit(treble);
        double speed = Math.Max(0, Math.Min(300,motionSpeed)) / 100.0;
        double now = Double.IsNaN(elapsedSeconds) || Double.IsInfinity(elapsedSeconds) ? 0 : Math.Max(0,elapsedSeconds);
        RemixAdvance(scene, now, low, speed);
        RemixColors(accent, secondary);
        bool tunnel = scene == "Tunnel";
        g.Clear(background);
        string label = w < 88 ? (tunnel ? "ТОННЕЛЬ" : "КУБ") : (tunnel ? "ЦВЕТНОЙ ТОННЕЛЬ" : "СПЕКТРАЛЬНЫЙ КУБ");
        using (var font = new Font(FontFamily.GenericMonospace, 8, FontStyle.Bold, GraphicsUnit.Pixel))
        using (var brush = new SolidBrush(text))
        using (var format = new StringFormat { Alignment = StringAlignment.Center })
            g.DrawString(label, font, brush, new PointF(w * 0.5f, 1), format);
        var state = g.Save();
        try {
            const int top = 13;
            g.SetClip(new Rectangle(1, top, Math.Max(1, w-2), Math.Max(1,h-top-1)), CombineMode.Intersect);
            g.SmoothingMode = SmoothingMode.None;
            float cx = (w-1)*0.5f, cy = (top+h-1)*0.5f;
            double half = Math.Max(1, Math.Min(w-5,h-top-3)*0.5);
            using (var pen = new Pen(accent)) {
                if (tunnel) DrawRemixTunnel(pen, cx, cy, half, volume, mid, high, background);
                else DrawRemixCube(pen, cx, cy, half, volume, low, mid, high, background);
            }
        } finally { g.Restore(state); }
    }

    const double TunnelSpacing = 0.55, TunnelNear = 0.022, TunnelFar = TunnelSpacing * RemixRings;
    static PointF TunnelProject(PointF p, double depth, float cx, float cy, double focal) {
        return new PointF((float)(cx+p.X*focal/depth),(float)(cy+p.Y*focal/depth));
    }

    static PointF TunnelLerp(PointF a, PointF b, double fraction) {
        return new PointF((float)(a.X+(b.X-a.X)*fraction),(float)(a.Y+(b.Y-a.Y)*fraction));
    }

    static void TunnelLine(Pen pen, PointF a, double za, PointF b, double zb, float cx, float cy, double focal) {
        if (za < TunnelNear) {
            if (zb < TunnelNear) return;
            a = TunnelLerp(a,b,(TunnelNear-za)/(zb-za));
            za = TunnelNear;
        } else if (zb < TunnelNear) {
            b = TunnelLerp(b,a,(TunnelNear-zb)/(za-zb));
            zb = TunnelNear;
        }
        g.DrawLine(pen,TunnelProject(a,za,cx,cy,focal),TunnelProject(b,zb,cx,cy,focal));
    }

    static readonly PointF[] tunnelWallFace = new PointF[4];

    static void FillTunnelWall(SolidBrush wall, PointF frontA, PointF frontB,
                               PointF backA, PointF backB, double front, double back,
                               float cx, float cy, double focal) {
        if (back <= TunnelNear) return;
        if (front < TunnelNear) {
            double part = (TunnelNear - front) / (back - front);
            frontA = TunnelLerp(frontA, backA, part);
            frontB = TunnelLerp(frontB, backB, part);
            front = TunnelNear;
        }
        tunnelWallFace[0] = TunnelProject(frontA, front, cx, cy, focal);
        tunnelWallFace[1] = TunnelProject(frontB, front, cx, cy, focal);
        tunnelWallFace[2] = TunnelProject(backB, back, cx, cy, focal);
        tunnelWallFace[3] = TunnelProject(backA, back, cx, cy, focal);
        g.FillPolygon(wall, tunnelWallFace);
    }

    static void DrawRemixTunnel(Pen pen, float cx, float cy, double half, double volume,
                                double mid, double high, Color bg) {
        // Keep the ring behind the near plane for clipped struts; its rim already lies outside the viewport.
        int first = (int)Math.Floor((remixTravel + TunnelNear) / TunnelSpacing);
        int last = (int)Math.Floor((remixTravel + TunnelFar) / TunnelSpacing);
        double turn = TunnelTurn(tunnelClock);
        double direction = tunnelDirection*Math.PI/4;
        double steerX = Math.Cos(direction)*turn, steerY = Math.Sin(direction)*turn;
        double cameraX = Math.Sin(remixTravel*0.91)*0.20 + remixSway*0.17 + steerX*0.19;
        double cameraY = Math.Sin(remixTravel*0.54)*0.12 + remixEnvelope*0.07 + steerY*0.19;
        double roll = TunnelRoll(tunnelClock)+Math.Sin(remixTravel*0.61)*0.10+remixSway*.37+steerX*.38;
        double cr = Math.Cos(roll), sr = Math.Sin(roll);
        double focus = half*(0.68 + volume*0.13 + remixEnvelope*0.10);
        cx += (float)(half*remixSway*0.20);
        using (var wall = new SolidBrush(bg))
        for (int worldRing = last; worldRing >= first; worldRing--) {
            double worldZ = worldRing*TunnelSpacing, z = worldZ-remixTravel;
            double bend = Math.Sin(worldZ*0.91)*0.20-cameraX;
            double rise = Math.Sin(worldZ*0.54)*0.12-cameraY;
            // Shift the vanishing point without altering the shared near plane. Vanishes at the rim crossing.
            double look = z*.36;
            bend -= steerX*look;
            rise -= steerY*look;
            double radius = 0.93 + 0.075*Math.Cos(worldZ*1.71) + volume*0.08;
            double twist = Math.Sin(worldZ*0.54)*0.16 + mid*0.18;
            double fade = (0.37 + 0.56*(1-RemixUnit(z/TunnelFar))) * RemixUnit((TunnelFar-z)/TunnelSpacing);
            for (int side = 0; side < RemixSides; side++) {
                double angle = side*Math.PI/4+twist;
                double x = Math.Cos(angle)*radius+bend, y = Math.Sin(angle)*radius+rise;
                remixFront[side] = new PointF((float)(x*cr-y*sr),(float)(y*cr+x*sr));
            }
            // Camera-space panels are clipped exactly like the seams; consecutive panels share vertices.
            if (worldRing < last) {
                double rearZ = z + TunnelSpacing;
                double range = RemixUnit(1 - z / TunnelFar);
                double farFade = RemixUnit((TunnelFar - z) / TunnelSpacing);
                for (int side = 0; side < RemixSides; side++) {
                    int other = (side + 1) % RemixSides;
                    double angle = (side + 0.5) * Math.PI / 4;
                    double lighting = 0.07 * Math.Cos(angle - 0.7) + 0.025 * Math.Sin(worldZ*1.6 + angle*2);
                    Color hue = remixPalette[(worldRing + side / 2)&7];
                    double lowGlow = 0.037 * remixEnvelope * (0.5 + 0.5 * Math.Cos(angle+worldZ*0.72));
                    wall.Color = RemixMix(bg,hue,farFade*(0.255+0.155*range+lighting+lowGlow));
                    FillTunnelWall(wall,remixFront[side],remixFront[other],remixRear[side],remixRear[other],z,rearZ,cx,cy,focus);
                }
            }
            for (int side = 0; side < RemixSides; side++) {
                int next = (side+1)%RemixSides;
                Color color = remixPalette[(worldRing+side/2)&7];
                pen.Width = 1;
                if (z >= TunnelNear && fade > 0) {
                    pen.Color = RemixMix(bg,color,fade*0.79);
                    if (pen.Color.ToArgb()!=bg.ToArgb())
                        TunnelLine(pen,remixFront[side],z,remixFront[next],z,cx,cy,focus);
                }
                if (worldRing == last) continue;
                double rearZ = z+TunnelSpacing;
                double railFade = fade * RemixUnit((TunnelFar-rearZ)/TunnelSpacing);
                pen.Color = RemixMix(bg,color,railFade*(0.53 + 0.22*high));
                if (pen.Color.ToArgb()!=bg.ToArgb())
                    TunnelLine(pen,remixFront[side],z,remixRear[side],rearZ,cx,cy,focus);
                if (((side+worldRing)&3)==0) {
                    pen.Color = RemixMix(bg,remixPalette[(worldRing+side+3)&7],railFade*(0.40+0.40*high));
                    if (pen.Color.ToArgb()!=bg.ToArgb()) {
                        PointF a = remixFront[side], b = remixRear[side], c = remixRear[next];
                        TunnelLine(pen,TunnelLerp(a,b,0.37),z+0.37*TunnelSpacing,
                            TunnelLerp(a,c,0.63),z+0.63*TunnelSpacing,cx,cy,focus);
                    }
                }
            }
            Array.Copy(remixFront, remixRear, RemixSides);
        }
    }

    static PointF RemixFacePoint(double x, double y) {
        PointF a=remixFace[0], b=remixFace[1], c=remixFace[2], d=remixFace[3];
        return new PointF((float)((a.X*(1-x)+b.X*x)*(1-y)+(d.X*(1-x)+c.X*x)*y),
                          (float)((a.Y*(1-x)+b.Y*x)*(1-y)+(d.Y*(1-x)+c.Y*x)*y));
    }

    static void DrawRemixCube(Pen pen, float cx, float cy, double half, double volume,
                              double bass, double mids, double highs, Color bg) {
        double yaw=0.66+remixTravel*0.47, pitch=0.44+remixTravel*0.28;
        double sy=Math.Sin(yaw), cr=Math.Cos(yaw), sp=Math.Sin(pitch), cp=Math.Cos(pitch);
        double xs=0.77+0.24*bass, ys=0.77+0.25*mids, zs=0.77+0.22*highs;
        double focal=half*(1.36+0.17*volume+0.15*remixEnvelope);
        for (int i=0;i<8;i++) {
            double x=(i&1)==0?-xs:xs, y=(i&2)==0?-ys:ys, z=(i&4)==0?-zs:zs;
            x += y*z*(mids-0.25)*0.22;
            y += x*z*(highs-0.25)*0.20;
            double xx=x*cr+z*sy, zz=z*cr-x*sy;
            double yy=y*cp-zz*sp;
            remixCubeZ[i]=3.20+y*sp+zz*cp;
            remixCube[i]=RemixProject(xx,yy,remixCubeZ[i],cx,cy,focal);
        }
        int hueStep = (int)Math.Floor(remixTravel*0.81);
        for (int pass=0;pass<2;pass++) {
            for (int face=0;face<6;face++) {
                double depth=0;
                for (int j=0;j<4;j++) {
                    int index=remixFaces[face*4+j];
                    remixFace[j]=remixCube[index];
                    depth+=remixCubeZ[index];
                }
                bool near=depth<=12.8;
                if (near!=(pass==1)) continue;
                double response=face<2?highs:face<4?mids:bass;
                Color faceColor=remixPalette[(face+hueStep)&7];
                Color insert=remixPalette[(face+hueStep+2+(remixSide>0?1:0))&7];
                pen.Width=near?1.15f:1f;
                pen.Color=RemixMix(bg,faceColor,near?0.78+0.20*response:0.35);
                g.DrawPolygon(pen,remixFace);
                if (!near) continue;
                double margin=0.27-0.13*response;
                pen.Width=1;
                pen.Color=RemixMix(bg,insert,0.50+0.32*response);
                PointF a=RemixFacePoint(margin,margin), b=RemixFacePoint(1-margin,margin);
                PointF c=RemixFacePoint(1-margin,1-margin), d=RemixFacePoint(margin,1-margin);
                g.DrawLine(pen,a,b); g.DrawLine(pen,b,c); g.DrawLine(pen,c,d); g.DrawLine(pen,d,a);
                if ((face&1)==0) {
                    g.DrawLine(pen,RemixFacePoint(margin,0.5),RemixFacePoint(1-margin,0.5));
                    g.DrawLine(pen,RemixFacePoint(0.5,margin),RemixFacePoint(0.5,1-margin));
                } else {
                    g.DrawLine(pen,RemixFacePoint(margin,margin),RemixFacePoint(1-margin,1-margin));
                    g.DrawLine(pen,RemixFacePoint(margin,1-margin),RemixFacePoint(1-margin,margin));
                }
                for (int bolt=0;bolt<4;bolt++) {
                    double bx=(bolt&1)==0?0.12:0.88, by=(bolt&2)==0?0.12:0.88;
                    double span=0.028+0.035*response;
                    g.DrawLine(pen,RemixFacePoint(bx-span,by),RemixFacePoint(bx+span,by));
                }
            }
        }
    }
}
