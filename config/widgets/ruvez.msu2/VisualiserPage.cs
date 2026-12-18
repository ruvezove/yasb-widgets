using System;
using System.Drawing;
using System.Globalization;

partial class Screen {
    const int VisualiserBandLimit = 24;
    static int visualiserMinHz, visualiserMaxHz;
    static string visualiserMinLabel, visualiserMaxLabel;
    static void UpdateMusicAxes(int minHz, int maxHz) {
        if (minHz == visualiserMinHz && maxHz == visualiserMaxHz) return;
        visualiserMinHz = minHz;
        visualiserMaxHz = maxHz;
        visualiserMinLabel = minHz.ToString(CultureInfo.InvariantCulture) + " Гц";
        visualiserMaxLabel = maxHz.ToString(CultureInfo.InvariantCulture) + " Гц";
    }

    static void VisualiserPage(float[] bands, bool active, double elapsedSeconds, int motionSpeedPercent,
        Color accent, Color text, Color secondary, Color background, int minHz = 0, int maxHz = 0) {
        g.Clear(background);
        int count = bands == null ? 0 : Math.Min(bands.Length, VisualiserBandLimit);
        UpdateMusicAxes(minHz, maxHz);
        if (!active || count == 0) {
            Text("ТИШИНА", -1, (h - 14) / 2, 11, text);
            return;
        }

        bool showAxis = !Portrait && minHz > 0 && maxHz > minHz;
        int graphTop = 18, graphBottom = h - (Portrait ? 28 : showAxis ? 25 : 17);
        int graphHeight = graphBottom - graphTop;
        int graphWidth = w - 12;
        int gap = graphWidth >= count * 4 ? 2 : 1;
        Text("СПЕКТР", -1, 3, 10, text);
        if (showAxis) {
            Text(visualiserMinLabel, 6, graphBottom + 1, 9, secondary);
            Text(visualiserMaxLabel, -2, graphBottom + 1, 9, secondary);
        }

        using (var bar = new SolidBrush(accent))
        {
            for (int i = 0; i < count; i++) {
                float sample = bands[i];
                float level = float.IsNaN(sample) || float.IsInfinity(sample)
                    ? 0 : Math.Max(0, Math.Min(1, sample));

                int left = 6 + graphWidth * i / count;
                int right = 6 + graphWidth * (i + 1) / count;
                int width = Math.Max(1, right - left - gap);
                int height = (int)Math.Round(level * graphHeight);
                if (height > 0) g.FillRectangle(bar, left, graphBottom - height, width, height);
            }
        }
    }
}

partial class Screen {
    static bool IsSpatialScene(string name) {
        return name == "Terrain" || name == "Orbits" || name == "Wavefield";
    }

    static bool IsMusicRetroScene(string name) {
        return name == "Starflight" || name == "Kaleidoscope" || name == "Plasma" || name == "Spiral" || name == "Shards";
    }

    static float MusicRetroVolume(float[] lows, float[] highs) {
        if (lows == null || highs == null) return 0;
        int count=Math.Min(lows.Length, highs.Length);
        double energy=0, peak=0;
        for (int i=0;i<count;i++) {
            double low=RemixUnit(Math.Abs(lows[i])), high=RemixUnit(Math.Abs(highs[i]));
            energy+=(low*low+high*high)*0.5;
            peak=Math.Max(peak,Math.Max(low,high));
        }
        return count==0?0:(float)(0.74*Math.Sqrt(energy/count)+0.26*peak);
    }

    static string ParseMusicScene(string name) {
        if (string.IsNullOrEmpty(name)) return "Spectrum";
        if (IsMusicRetroScene(name) || IsSpatialScene(name)) return name;
        switch (name) {
            case "Spectrum": case "Mirror": case "Scope": case "Retro": case "Tunnel": case "Cube": return name;
            default: throw new ArgumentException("Invalid music visualiser scene");
        }
    }

    static void DrawMusicScene(string scene, float[] bands, float[] lows, float[] highs,
        bool active, Color[] colors, int minHz, int maxHz, float bass = 0, double elapsedSeconds = 0, int motionSpeed = 100, float mids = 0, float treble = 0) {
        if (scene == "Spectrum" || !active) {
            if (scene == "Tunnel" || scene == "Cube") ResetMusicDepth();
            if (scene == "Terrain") ResetSpectrumTerrain();
            VisualiserPage(bands, active, 0, 100, colors[0], colors[1], colors[2], colors[3], minHz, maxHz);
            return;
        }
        if (scene == "Tunnel" || scene == "Cube") {
            DrawMusicDepth(scene, lows, highs, bass, mids, treble, elapsedSeconds, motionSpeed, colors);
            return;
        }
        g.Clear(colors[3]);
        if (scene == "Terrain") {
            DrawSpectrumTerrain(bands,bass,mids,treble,elapsedSeconds,motionSpeed,colors);
            return;
        }
        if (scene == "Orbits" || scene == "Wavefield") {
            DrawMusicOrbitWave(scene,bass,mids,treble,MusicRetroVolume(lows,highs),elapsedSeconds,motionSpeed,colors);
            return;
        }
        if (IsMusicRetroScene(scene)) {
            float volume=MusicRetroVolume(lows, highs);
            if (scene == "Spiral" || scene == "Shards")
                DrawMusicTrails(scene, bass, mids, treble, volume, elapsedSeconds, motionSpeed, colors);
            else DrawMusicRetro(scene, bass, mids, treble, volume, elapsedSeconds, motionSpeed, colors);
            return;
        }
        UpdateMusicAxes(minHz, maxHz);
        const int top = 18;
        bool scope = scene == "Scope";
        bool axis = !scope && !Portrait && minHz > 0 && maxHz > minHz;
        int bottom = h - (Portrait ? 28 : axis ? 25 : 17);
        string title = scene == "Mirror" ? "ЗЕРКАЛО" : scope ? "ОСЦИЛЛ." : "РЕТРО";
        Text(title, -1, 3, 10, colors[1]);
        if (axis) {
            Text(visualiserMinLabel, 6, bottom + 1, 9, colors[2]);
            Text(visualiserMaxLabel, -2, bottom + 1, 9, colors[2]);
        }
        if (scope) DrawMusicScope(lows, highs, top, bottom, colors);
        else if (scene == "Mirror") DrawMirrorSpectrum(bands, top, bottom, colors);
        else DrawRetroSpectrum(bands, top, bottom, colors);
    }

    static Color MusicTint(Color color, int strength) {
        return Color.FromArgb(strength, color.R, color.G, color.B);
    }

    static float MusicLevel(float value) {
        return float.IsNaN(value) || float.IsInfinity(value) ? 0 : Math.Max(-1, Math.Min(1, value));
    }

    static void DrawMirrorSpectrum(float[] bands, int top, int bottom, Color[] colors) {
        int middle = (top + bottom) / 2;
        int reach = (bottom - top - 2) / 2;
        int graphWidth = w - 12;
        int count = Math.Min(bands.Length, VisualiserBandLimit);
        using (var rail = new Pen(MusicTint(colors[2], 105)))
        using (var upper = new SolidBrush(MusicTint(colors[0], 210)))
        using (var lower = new SolidBrush(MusicTint(colors[0], 106)))
        using (var cap = new SolidBrush(colors[0])) {
            g.DrawLine(rail, 6, middle, w - 7, middle);
            for (int i = 0; i < count; i++) {
                int x = 6 + graphWidth * i / count;
                int slot = Math.Max(1, (graphWidth * (i + 1) / count + 6 - x) - (graphWidth >= count * 4 ? 2 : 1));
                int length = (int)Math.Round(Math.Max(0, MusicLevel(bands[i])) * reach);
                if (length == 0) continue;
                g.FillRectangle(upper, x, middle - length, slot, length);
                g.FillRectangle(lower, x, middle + 1, slot, length);
                g.FillRectangle(cap, x, middle - length, slot, 1);
            }
        }
    }

    static void DrawMusicScope(float[] lows, float[] highs, int top, int bottom, Color[] colors) {
        int middle = (top + bottom) / 2;
        int reach = Math.Max(0, (bottom - top - 4) / 2);
        int right = w - 7;
        int count = Math.Min(lows.Length, highs.Length);
        if (count < 2) return;
        using (var grid = new Pen(MusicTint(colors[2], 68)))
        using (var envelope = new Pen(MusicTint(colors[0], 110)))
        using (var trace = new Pen(colors[0])) {
            grid.DashStyle = System.Drawing.Drawing2D.DashStyle.Dot;
            for (int i = 1; i < 4; i++) {
                int row = top + (bottom - top) * i / 4;
                int column = 6 + (right - 6) * i / 4;
                g.DrawLine(grid, 6, row, right, row);
                g.DrawLine(grid, column, top, column, bottom);
            }
            int prevX = 6, prevY = middle;
            for (int i = 0; i < count; i++) {
                int x = 6 + (right - 6) * i / (count - 1);
                int a = middle - (int)Math.Round(MusicLevel(lows[i]) * reach);
                int b = middle - (int)Math.Round(MusicLevel(highs[i]) * reach);
                int midY = (a + b) / 2;
                if (a != b) g.DrawLine(envelope, x, a, x, b);
                if (i != 0) g.DrawLine(trace, prevX, prevY, x, midY);
                prevX = x;
                prevY = midY;
            }
        }
    }

    static void DrawRetroSpectrum(float[] bands, int top, int bottom, Color[] colors) {
        int graphWidth = w - 12;
        int count = Math.Min(bands.Length, VisualiserBandLimit);
        int rows = Math.Max(4, Math.Min(18, (bottom - top) / 3));
        using (var faint = new SolidBrush(MusicTint(colors[2], 32)))
        using (var lit = new SolidBrush(MusicTint(colors[0], 171)))
        using (var tip = new SolidBrush(colors[0])) {
            for (int i = 0; i < count; i++) {
                int x = 6 + graphWidth * i / count;
                int slot = Math.Max(1, (graphWidth * (i + 1) / count + 6 - x) - (graphWidth >= count * 4 ? 2 : 1));
                int level = (int)Math.Round(Math.Max(0, MusicLevel(bands[i])) * rows);
                for (int row = 0; row < rows; row++) {
                    int hi = bottom - (bottom - top) * (row + 1) / rows;
                    int lo = bottom - (bottom - top) * row / rows;
                    g.FillRectangle(row >= level ? faint : row == level - 1 ? tip : lit,
                        x, hi, slot, Math.Max(1, lo - hi - 2));
                }
            }
        }
    }
}


sealed class MusicBassPulse {
    double baseline, previous = -1;

    public float Update(float bass, bool active, double now) {
        if (!active) {
            baseline = 0;
            previous = -1;
            return 0;
        }
        double current = Math.Sqrt(Math.Max(0, Math.Min(1, bass)));
        double seconds = previous < 0 ? 0.033 : Math.Max(0, Math.Min(0.15, now - previous));
        previous = now;
        double onset = Math.Max(0, current - baseline - 0.035);
        baseline += (current - baseline) * (1 - Math.Exp(-seconds / 0.26));
        return (float)Math.Min(1, 0.52 * current + 1.18 * onset);
    }
}