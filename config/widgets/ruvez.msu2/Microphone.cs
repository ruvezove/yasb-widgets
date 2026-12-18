using System;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Threading;

partial class Screen {
    [ComImport, Guid("1CB9AD4C-DBFA-4C32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface AudioClient {
        void Initialize(int shareMode, uint flags, long bufferDuration, long period, IntPtr format, IntPtr session);
        void GetBufferSize(out uint frames);
        void GetStreamLatency(out long latency);
        void GetCurrentPadding(out uint frames);
        void IsFormatSupported(int shareMode, IntPtr format, IntPtr closestMatch);
        void GetMixFormat(out IntPtr format);
        void GetDevicePeriod(out long defaultPeriod, out long minimumPeriod);
        void Start();
        void Stop();
        void Reset();
        void SetEventHandle(IntPtr handle);
        void GetService(ref Guid id, [MarshalAs(UnmanagedType.IUnknown)] out object service);
    }

    [ComImport, Guid("C8ADBD64-E71E-48A0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface AudioCaptureClient {
        void GetBuffer(out IntPtr data, out int frames, out uint flags, IntPtr position, IntPtr timestamp);
        void ReleaseBuffer(int frames);
        void GetNextPacketSize(out int frames);
    }

    [StructLayout(LayoutKind.Sequential, Pack = 2)]
    struct WaveFormat {
        public ushort Tag, Channels;
        public uint SampleRate, BytesPerSecond;
        public ushort BlockAlign, BitsPerSample, ExtraSize;
    }

    const int CaptureEndpoint = 1;
    const int ConsoleRole = 0;
    const uint SilentPacket = 2;
    static readonly Guid FloatFormat = new Guid("00000003-0000-0010-8000-00AA00389B71");
    static readonly Guid PcmFormat = new Guid("00000001-0000-0010-8000-00AA00389B71");
    static volatile float microphonePeak = -1;

    static void ReadMicrophone() {
        while (true) {
            Devices devices = null;
            Device device = null;
            try {
                devices = (Devices)new Enumerator();
                devices.Default(CaptureEndpoint, ConsoleRole, out device);
                string endpointId;
                device.GetId(out endpointId);
                ReadMicrophoneEndpoint(devices, device, endpointId);
            } catch (COMException) {
                Thread.Sleep(100);
            } catch (NotSupportedException) {
                Thread.Sleep(100);
            } finally {
                microphonePeak = -1;
                if (device != null) Marshal.ReleaseComObject(device);
                if (devices != null) Marshal.ReleaseComObject(devices);
            }
            Thread.Sleep(350);
        }
    }

    static void ReadMicrophoneEndpoint(Devices devices, Device device, string endpointId) {
        object instance;
        Guid classId = typeof(AudioClient).GUID;
        device.Activate(ref classId, 23, IntPtr.Zero, out instance);
        var client = (AudioClient)instance;
        AudioCaptureClient capture = null;
        bool started = false;
        IntPtr formatData = IntPtr.Zero;
        try {
            client.GetMixFormat(out formatData);
            var format = (WaveFormat)Marshal.PtrToStructure(formatData, typeof(WaveFormat));
            int tag = format.Tag;
            if (tag == 0xfffe && format.ExtraSize >= 22) {
                var subtype = (Guid)Marshal.PtrToStructure(IntPtr.Add(formatData, 24), typeof(Guid));
                tag = subtype == FloatFormat ? 3 : subtype == PcmFormat ? 1 : 0;
            }
            int bytesPerSample = format.BitsPerSample / 8;
            bool floating = tag == 3 && (bytesPerSample == 4 || bytesPerSample == 8);
            bool integer = tag == 1 && bytesPerSample >= 1 && bytesPerSample <= 4;
            if ((!floating && !integer) || format.Channels == 0 || format.BlockAlign != format.Channels * bytesPerSample)
                throw new NotSupportedException();

            client.Initialize(0, 0, 1000000, 0, formatData, IntPtr.Zero);
            Guid serviceId = typeof(AudioCaptureClient).GUID;
            client.GetService(ref serviceId, out instance);
            capture = (AudioCaptureClient)instance;
            client.Start();
            started = true;

            byte[] buffer = new byte[0];
            double peakInWindow = 0;
            var time = Stopwatch.StartNew();
            long nextLevel = 50;
            long nextEndpointCheck = 500;
            while (true) {
                int available;
                capture.GetNextPacketSize(out available);
                while (available > 0) {
                    IntPtr samples;
                    int frames;
                    uint flags;
                    capture.GetBuffer(out samples, out frames, out flags, IntPtr.Zero, IntPtr.Zero);
                    try {
                        if ((flags & SilentPacket) == 0 && frames > 0) {
                            int byteCount = frames * format.BlockAlign;
                            if (buffer.Length < byteCount) buffer = new byte[byteCount];
                            Marshal.Copy(samples, buffer, 0, byteCount);
                            for (int index = 0; index < byteCount; index += bytesPerSample) {
                                double value = Math.Abs(ReadSample(buffer, index, bytesPerSample, floating));
                                if (value > peakInWindow) peakInWindow = value;
                            }
                        }
                    } finally {
                        capture.ReleaseBuffer(frames);
                    }
                    capture.GetNextPacketSize(out available);
                }

                long now = time.ElapsedMilliseconds;
                if (now >= nextLevel) {
                    microphonePeak = (float)Math.Min(1, peakInWindow);
                    peakInWindow = 0;
                    nextLevel = now + 50;
                }
                if (now >= nextEndpointCheck) {
                    Device current;
                    devices.Default(CaptureEndpoint, ConsoleRole, out current);
                    try {
                        string currentId;
                        current.GetId(out currentId);
                        if (!String.Equals(currentId, endpointId, StringComparison.Ordinal)) return;
                    } finally {
                        Marshal.ReleaseComObject(current);
                    }
                    nextEndpointCheck = now + 500;
                }
                Thread.Sleep(10);
            }
        } finally {
            if (started) {
                try { client.Stop(); } catch (COMException) { }
            }
            if (capture != null) Marshal.ReleaseComObject(capture);
            Marshal.ReleaseComObject(client);
            Marshal.FreeCoTaskMem(formatData);
        }
    }

    static double ReadSample(byte[] data, int index, int width, bool floating) {
        if (floating) return width == 4 ? BitConverter.ToSingle(data, index) : BitConverter.ToDouble(data, index);
        switch (width) {
            case 1: return (data[index] - 128) / 128.0;
            case 2: return BitConverter.ToInt16(data, index) / 32768.0;
            case 3: return ((sbyte)data[index + 2] << 16 | data[index + 1] << 8 | data[index]) / 8388608.0;
            default: return BitConverter.ToInt32(data, index) / 2147483648.0;
        }
    }

    static void MicrophonePage() {
        double level = microphonePeak;
        int top = Portrait ? 40 : h == 80 ? 13 : 3;
        int size = w == 60 ? 8 : 12;
        Text("МИКРОФОН", -1, top, 10, cyan);
        if (level < 0) {
            Fit("Нет сигнала", -1, top + 14, w - 8, size, gold);
            return;
        }

        double dbfs = 20 * Math.Log10(level);
        string number = level == 0 ? "-inf" : dbfs.ToString("0.0", CultureInfo.InvariantCulture);
        Text(number + " dBFS", -1, top + 14, size, Color.White);
        int span = w - 16;
        int active = (int)Math.Round(span * Math.Max(0, (60 + dbfs) / 60));
        g.FillRectangle(Brushes.DarkSlateGray, 8, top + 32, span, 5);
        if (active > 0) g.FillRectangle(Brushes.Turquoise, 8, top + 32, active, 5);
    }
}
