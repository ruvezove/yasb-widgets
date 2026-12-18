using System;
using System.Diagnostics;
using System.IO;
using System.Globalization;
using System.Text;
using System.Runtime.InteropServices;
using System.Threading;

partial class Screen {
    const int MusicSpectrumBandCount = 12;
    const int SpectrumSize = 2048;
    const int MusicWaveformPointCount = 96;
    static readonly float[] waveformLows = new float[MusicWaveformPointCount];
    static readonly float[] waveformHighs = new float[MusicWaveformPointCount];
    const uint LoopbackStream = 0x00020000;
    static readonly object spectrumGate = new object();
    static float[] spectrumBands = new float[MusicSpectrumBandCount];
    static string spectrumSession = "";
    static string spectrumMetadata;
    static bool captureWaveform, captureDepthBands;
    static float musicBass, musicMids, musicTreble;
    static readonly string spectrumTempToken = Guid.NewGuid().ToString("N");

    static void ConfigureMusicSpectrum(int bands, string session, bool waveform = false, bool depthBands = false) {
        lock (spectrumGate) {
            spectrumBands = new float[bands == 0 ? MusicSpectrumBandCount : Math.Max(4, Math.Min(24, bands))];
            spectrumSession = session ?? "";
            spectrumMetadata = null;
            spectrumActive = false;
            captureWaveform = waveform;
            captureDepthBands = depthBands;
            musicBass = musicMids = musicTreble = 0;
            spectrumLowHz = spectrumHighHz = 0;
        }
        WriteSpectrumMetadata(0, null);
    }

    static void WriteSpectrumMetadata(int sampleRate, int[] bins) {
        var text = new StringBuilder("{\"session\":\"");
        foreach (char value in spectrumSession) {
            if (value < 32 || value > 126 || value == '\\' || value == '"')
                text.Append("\\u").Append(((int)value).ToString("x4", CultureInfo.InvariantCulture));
            else text.Append(value);
        }
        text.Append("\",\"sampleRate\":").Append(sampleRate).Append(",\"bands\":[");
        if (bins != null) {
            for (int i = 0; i + 1 < bins.Length; i++) {
                if (i > 0) text.Append(',');
                text.Append("{\"low\":").Append((bins[i] * (double)sampleRate / SpectrumSize).ToString("R", CultureInfo.InvariantCulture));
                text.Append(",\"high\":").Append((bins[i + 1] * (double)sampleRate / SpectrumSize).ToString("R", CultureInfo.InvariantCulture)).Append('}');
            }
        }
        text.Append("]}");
        string json = text.ToString();
        if (String.Equals(spectrumMetadata, json, StringComparison.Ordinal)) return;
        string path = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "YASB", "MSU2.spectrum.json");
        string temporary = path + "." + spectrumTempToken + ".tmp";
        try {
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            File.WriteAllText(temporary, json);
            if (File.Exists(path)) File.Replace(temporary, path, null);
            else File.Move(temporary, path);
            spectrumMetadata = json;
        } catch (IOException) {
        } catch (UnauthorizedAccessException) {
        } finally {
            try { File.Delete(temporary); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }
    }
    static bool spectrumActive;
    static int spectrumLowHz, spectrumHighHz;

    static void GetMusicSpectrumSpan(out int lowHz, out int highHz) {
        lock (spectrumGate) {
            lowHz = spectrumLowHz;
            highHz = spectrumHighHz;
        }
    }

    static void SetMusicSpectrumSpan(int lowHz, int highHz) {
        lock (spectrumGate) {
            spectrumLowHz = lowHz;
            spectrumHighHz = highHz;
        }
    }

    static bool CopyMusicSpectrum(float[] bands) {
        float bass, mids, treble;
        return CopyMusicSpectrum(bands, out bass, out mids, out treble);
    }

    static bool CopyMusicSpectrum(float[] bands, out float bass, out float mids, out float treble) {
        lock (spectrumGate) {
            Array.Copy(spectrumBands, bands, Math.Min(spectrumBands.Length, bands.Length));
            if (bands.Length > spectrumBands.Length) Array.Clear(bands, spectrumBands.Length, bands.Length - spectrumBands.Length);
            bass = spectrumActive ? musicBass : 0;
            mids = spectrumActive ? musicMids : 0;
            treble = spectrumActive ? musicTreble : 0;
            return spectrumActive;
        }
    }

    static bool CopyMusicWaveform(float[] lows, float[] highs, out float bass, out float mids, out float treble) {
        if (lows == null || highs == null || lows.Length != highs.Length ||
            lows.Length == 0 || lows.Length > MusicWaveformPointCount || Object.ReferenceEquals(lows, highs))
            throw new ArgumentException("Waveform needs two distinct matched buffers of 1 to 96 points");
        lock (spectrumGate) {
            bass = spectrumActive ? musicBass : 0;
            mids = spectrumActive ? musicMids : 0;
            treble = spectrumActive ? musicTreble : 0;
            if (!spectrumActive) {
                Array.Clear(lows, 0, lows.Length);
                Array.Clear(highs, 0, highs.Length);
                return false;
            }
            for (int i = 0; i < lows.Length; i++) {
                int first = i * MusicWaveformPointCount / lows.Length;
                int end = ((i + 1) * MusicWaveformPointCount + lows.Length - 1) / lows.Length;
                float low = waveformLows[first], high = waveformHighs[first];
                for (int j = first + 1; j < end; j++) {
                    low = Math.Min(low, waveformLows[j]);
                    high = Math.Max(high, waveformHighs[j]);
                }
                lows[i] = low;
                highs[i] = high;
            }
            return true;
        }
    }

    static void PublishMusicSpectrum(SpectrumAnalyser analyser, bool active) {
        lock (spectrumGate) {
            if (active) {
                Array.Copy(analyser.Bands, spectrumBands, spectrumBands.Length);
                if (captureWaveform) {
                    Array.Copy(analyser.Lows, waveformLows, MusicWaveformPointCount);
                    Array.Copy(analyser.Highs, waveformHighs, MusicWaveformPointCount);
                }
            } else Array.Clear(spectrumBands, 0, spectrumBands.Length);
            musicBass = active ? analyser.Bass : 0;
            musicMids = active ? analyser.Mids : 0;
            musicTreble = active ? analyser.Treble : 0;
            spectrumActive = active;
        }
    }

    sealed class SpectrumAnalyser {
        readonly double[] ring;
        readonly int waveformFrames;
        readonly int depthFirst, depthMid, depthHigh, depthEnd;
        public float Bass { get; private set; }
        public float Mids { get; private set; }
        public float Treble { get; private set; }
        public int RetainedFrames { get { return ring.Length; } }
        readonly double[] real = new double[SpectrumSize], imaginary = new double[SpectrumSize];
        readonly double[] window = new double[SpectrumSize];
        int cursor;
        public readonly float[] Bands;
        public readonly float[] Lows = new float[MusicWaveformPointCount];
        public readonly float[] Highs = new float[MusicWaveformPointCount];
        public readonly int[] Bins;

        static int MusicBin(int frequency, int sampleRate) {
            return Math.Min(SpectrumSize / 2, Math.Max(1, (int)Math.Ceiling(frequency * (double)SpectrumSize / sampleRate)));
        }

        public SpectrumAnalyser(int sampleRate, int bands, bool measureDepth = false) {
            if (measureDepth) {
                depthFirst = MusicBin(40, sampleRate);
                depthMid = MusicBin(180, sampleRate);
                depthHigh = MusicBin(2200, sampleRate);
                depthEnd = MusicBin(12000, sampleRate);
            }
            waveformFrames = sampleRate / 25;
            int capacity = SpectrumSize;
            while (capacity < waveformFrames) capacity <<= 1;
            ring = new double[capacity];
            Bands = new float[bands];
            Bins = new int[bands + 1];
            int last = SpectrumSize / 2;
            Bins[0] = Math.Max(1, (int)Math.Floor(40.0 * SpectrumSize / sampleRate));
            Bins[bands] = last;
            for (int i = 1; i < bands; i++) {
                double edge = 40 * Math.Pow(sampleRate / 80.0, i / (double)bands);
                int bin = (int)Math.Ceiling(edge * SpectrumSize / sampleRate);
                Bins[i] = Math.Max(Bins[i - 1] + 1, Math.Min(last - (bands - i), bin));
            }
            for (int i = 0; i < SpectrumSize; i++)
                window[i] = 0.5 - 0.5 * Math.Cos(2 * Math.PI * i / (SpectrumSize - 1));
        }

        public void Add(double sample) {
            ring[cursor] = Double.IsNaN(sample) || Double.IsInfinity(sample) ? 0 : Math.Max(-1, Math.Min(1, sample));
            cursor = (cursor + 1) & (ring.Length - 1);
        }

        public void Clear() {
            Array.Clear(ring, 0, ring.Length);
            Array.Clear(Bands, 0, Bands.Length);
            cursor = 0;
            Bass = Mids = Treble = 0;
        }

        public void BuildWaveform() {
            int oldest = cursor - waveformFrames;
            for (int slot = 0; slot < MusicWaveformPointCount; slot++) {
                int first = oldest + slot * waveformFrames / MusicWaveformPointCount;
                int end = oldest + (slot + 1) * waveformFrames / MusicWaveformPointCount;
                float low = (float)ring[first & (ring.Length - 1)], high = low;
                for (int sample = first + 1; sample < end; sample++) {
                    float value = (float)ring[sample & (ring.Length - 1)];
                    low = Math.Min(low, value);
                    high = Math.Max(high, value);
                }
                Lows[slot] = low;
                Highs[slot] = high;
            }
        }

        float DepthLevel(int first, int end) {
            double peak = 0;
            for (int bin = first; bin < end; bin++)
                peak = Math.Max(peak, real[bin] * real[bin] + imaginary[bin] * imaginary[bin]);
            return (float)Math.Min(1, 4 * Math.Sqrt(peak) / (SpectrumSize - 1));
        }

        public bool Analyze() {
            double energy = 0;
            for (int i = 0; i < SpectrumSize; i++) {
                double sample = ring[(cursor - SpectrumSize + i) & (ring.Length - 1)];
                energy += sample * sample;
                real[i] = sample * window[i];
                imaginary[i] = 0;
            }
            Bass = Mids = Treble = 0;
            if (energy / SpectrumSize < 1e-7) {
                Array.Clear(Bands, 0, Bands.Length);
                return false;
            }

            for (int i = 1, j = 0; i < SpectrumSize; i++) {
                int bit = SpectrumSize >> 1;
                for (; (j & bit) != 0; bit >>= 1) j ^= bit;
                j ^= bit;
                if (i < j) {
                    double temp = real[i]; real[i] = real[j]; real[j] = temp;
                }
            }
            for (int length = 2; length <= SpectrumSize; length <<= 1) {
                double angle = -2 * Math.PI / length;
                double stepR = Math.Cos(angle), stepI = Math.Sin(angle);
                for (int start = 0; start < SpectrumSize; start += length) {
                    double wr = 1, wi = 0;
                    for (int i = start; i < start + length / 2; i++) {
                        int j = i + length / 2;
                        double tr = real[j] * wr - imaginary[j] * wi;
                        double ti = real[j] * wi + imaginary[j] * wr;
                        real[j] = real[i] - tr; imaginary[j] = imaginary[i] - ti;
                        real[i] += tr; imaginary[i] += ti;
                        double next = wr * stepR - wi * stepI;
                        wi = wr * stepI + wi * stepR; wr = next;
                    }
                }
            }

            if (depthFirst > 0) {
                Bass = DepthLevel(depthFirst, depthMid);
                Mids = DepthLevel(depthMid, depthHigh);
                Treble = DepthLevel(depthHigh, depthEnd);
            }

            for (int band = 0; band < Bands.Length; band++) {
                double peak = 0;
                for (int bin = Bins[band]; bin < Bins[band + 1]; bin++)
                    peak = Math.Max(peak, real[bin] * real[bin] + imaginary[bin] * imaginary[bin]);
                double db = 20 * Math.Log10(4 * Math.Sqrt(peak) / (SpectrumSize - 1));
                Bands[band] = (float)Math.Max(0, Math.Min(1, (db + 65) / 65));
            }
            return true;
        }
    }

    static void ClearMusicSpectrum(SpectrumAnalyser analyser) {
        analyser.Clear();
        PublishMusicSpectrum(null, false);
    }

    static void ReadMusicSpectrum() {
        while (true) {
            Devices devices = null;
            Device endpoint = null;
            try {
                devices = (Devices)new Enumerator();
                devices.Default(0, ConsoleRole, out endpoint);
                string id;
                endpoint.GetId(out id);
                CaptureMusicSpectrum(devices, endpoint, id);
            } catch (COMException) {
            } catch (NotSupportedException) {
            } finally {
                PublishMusicSpectrum(null, false);
                SetMusicSpectrumSpan(0, 0);
                WriteSpectrumMetadata(0, null);
                if (endpoint != null) Marshal.ReleaseComObject(endpoint);
                if (devices != null) Marshal.ReleaseComObject(devices);
            }
            Thread.Sleep(350);
        }
    }

    static void CaptureMusicSpectrum(Devices devices, Device endpoint, string endpointId) {
        object instance = null, captureInstance = null;
        AudioClient client = null;
        IntPtr formatData = IntPtr.Zero;
        bool started = false;
        try {
            Guid id = typeof(AudioClient).GUID;
            endpoint.Activate(ref id, 23, IntPtr.Zero, out instance);
            client = (AudioClient)instance;
            client.GetMixFormat(out formatData);
            var format = (WaveFormat)Marshal.PtrToStructure(formatData, typeof(WaveFormat));
            int tag = format.Tag;
            if (tag == 0xfffe && format.ExtraSize >= 22) {
                var subtype = (Guid)Marshal.PtrToStructure(IntPtr.Add(formatData, 24), typeof(Guid));
                tag = subtype == FloatFormat ? 3 : subtype == PcmFormat ? 1 : 0;
            }
            int width = format.BitsPerSample / 8;
            bool floating = tag == 3 && (width == 4 || width == 8);
            bool integer = tag == 1 && width >= 1 && width <= 4;
            if ((!floating && !integer) || format.SampleRate < 8000 || format.SampleRate > 768000 ||
                format.Channels == 0 || format.BlockAlign != format.Channels * width || format.BlockAlign > 4096)
                throw new NotSupportedException();
            long defaultPeriod, minimumPeriod;
            client.GetDevicePeriod(out defaultPeriod, out minimumPeriod);
            long missingPacketMs = Math.Max(20, (defaultPeriod * 2 + 9999) / 10000 + 10);
            client.Initialize(0, LoopbackStream, 1000000, 0, formatData, IntPtr.Zero);
            Guid service = typeof(AudioCaptureClient).GUID;
            client.GetService(ref service, out captureInstance);
            var capture = (AudioCaptureClient)captureInstance;
            client.Start();
            started = true;

            var analyser = new SpectrumAnalyser((int)format.SampleRate, spectrumBands.Length, captureDepthBands);
            SetMusicSpectrumSpan((int)(analyser.Bins[0] * format.SampleRate / SpectrumSize), (int)format.SampleRate / 2);
            spectrumMetadata = null;
            WriteSpectrumMetadata((int)format.SampleRate, analyser.Bins);
            byte[] bytes = new byte[16384];
            int chunkFrames = bytes.Length / format.BlockAlign;
            var clock = Stopwatch.StartNew();
            long nextEndpoint = 500, lastData = -1;
            while (true) {
                bool fresh = false;
                int available;
                capture.GetNextPacketSize(out available);
                while (available > 0) {
                    IntPtr data;
                    int frames;
                    uint flags;
                    capture.GetBuffer(out data, out frames, out flags, IntPtr.Zero, IntPtr.Zero);
                    try {
                        if (frames > 0) {
                            long packetTime = clock.ElapsedMilliseconds;
                            if (lastData >= 0 && packetTime - lastData > missingPacketMs) {
                                ClearMusicSpectrum(analyser);
                                fresh = false;
                            }
                            lastData = packetTime;
                        }
                        if (frames > 0 && ((flags & SilentPacket) != 0 || data == IntPtr.Zero)) {
                            ClearMusicSpectrum(analyser);
                            fresh = false;
                        } else if (frames > 0) {
                            double packetEnergy = 0;
                            int skip = Math.Max(0, frames - analyser.RetainedFrames);
                            for (int offset = skip; offset < frames;) {
                                int count = Math.Min(chunkFrames, frames - offset);
                                Marshal.Copy(IntPtr.Add(data, offset * format.BlockAlign), bytes, 0, count * format.BlockAlign);
                                for (int frame = 0; frame < count * format.BlockAlign; frame += format.BlockAlign) {
                                    double sample = 0;
                                    for (int channel = 0; channel < format.Channels; channel++)
                                        sample += ReadSample(bytes, frame + channel * width, width, floating);
                                    sample /= format.Channels;
                                    if (Double.IsNaN(sample) || Double.IsInfinity(sample)) sample = 0;
                                    packetEnergy += sample * sample;
                                    analyser.Add(sample);
                                }
                                offset += count;
                            }
                            if (packetEnergy / (frames - skip) < 1e-7) {
                                ClearMusicSpectrum(analyser);
                                fresh = false;
                            } else fresh = true;
                        }
                    } finally { capture.ReleaseBuffer(frames); }
                    capture.GetNextPacketSize(out available);
                }
                long now = clock.ElapsedMilliseconds;
                if (fresh) {
                    bool active = analyser.Analyze();
                    if (active && captureWaveform) analyser.BuildWaveform();
                    PublishMusicSpectrum(analyser, active);
                } else if (lastData >= 0 && now - lastData > missingPacketMs) {
                    ClearMusicSpectrum(analyser);
                    lastData = -1;
                }
                if (now >= nextEndpoint) {
                    if (spectrumMetadata == null) WriteSpectrumMetadata((int)format.SampleRate, analyser.Bins);
                    Device current = null;
                    try {
                        devices.Default(0, ConsoleRole, out current);
                        string currentId;
                        current.GetId(out currentId);
                        if (!String.Equals(currentId, endpointId, StringComparison.Ordinal)) return;
                    } finally { if (current != null) Marshal.ReleaseComObject(current); }
                    nextEndpoint = now + 500;
                }
                Thread.Sleep(10);
            }
        } finally {
            if (started) {
                try { client.Stop(); } catch (COMException) { }
            }
            if (captureInstance != null) Marshal.ReleaseComObject(captureInstance);
            if (instance != null) Marshal.ReleaseComObject(instance);
            Marshal.FreeCoTaskMem(formatData);
        }
    }
}
