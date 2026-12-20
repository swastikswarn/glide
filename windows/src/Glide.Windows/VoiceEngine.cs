using NAudio.CoreAudioApi;
using NAudio.Wave;

namespace Glide.Windows;

sealed class VoiceEngine : IDisposable
{
    public enum Mode { Call, NameOnly }

    readonly WaveFormat playbackFormat = new(24000, 16, 1);
    readonly MicConditioner conditioner = new();
    readonly RateConverter converter = new();
    readonly FrameAssembler assembler = new();
    readonly List<float> resampled = [];
    readonly List<byte[]> frames = [];
    IWaveIn? mic;
    WaveOutEvent? speaker;
    BufferedWaveProvider? playback;
    LoudnessMeter meter = new();
    DateTime lastChunk = DateTime.MinValue;
    DateTime playUntil = DateTime.MinValue;
    WaveFormat captureFormat = new(16000, 16, 1);
    Mode mode = Mode.Call;

    public event Action<byte[], LoudnessMeter>? Chunk;
    public bool MicMuted { get; set; }
    public bool Playing => DateTime.UtcNow < playUntil;
    public float Loudness => Math.Clamp(meter.Level * 10f, 0, 1);
    public bool Stalled => mic != null && (DateTime.UtcNow - lastChunk).TotalSeconds > 1.5;

    public void StartMic(Mode next = Mode.Call)
    {
        StopMic();
        mode = next;
        resampled.Clear();
        frames.Clear();
        try
        {
            StartWasapi(Role.Communications);
        }
        catch
        {
            try { StartWasapi(Role.Console); }
            catch { StartWaveIn(); }
        }
        lastChunk = DateTime.UtcNow;
    }

    public void StopMic()
    {
        if (mic == null) return;
        try { mic.StopRecording(); } catch { }
        mic.Dispose();
        mic = null;
    }

    public void Play(byte[] pcm)
    {
        if (mode == Mode.NameOnly) return;
        EnsureSpeaker();
        playback!.AddSamples(pcm, 0, pcm.Length);
        var seconds = pcm.Length / 48000.0;
        var until = DateTime.UtcNow.AddSeconds(seconds + 0.18);
        if (until > playUntil) playUntil = until;
    }

    public void Hush()
    {
        playback?.ClearBuffer();
        playUntil = DateTime.MinValue;
    }

    void StartWasapi(Role role)
    {
        var device = new MMDeviceEnumerator().GetDefaultAudioEndpoint(DataFlow.Capture, role);
        var capture = new WasapiCapture(device) { ShareMode = AudioClientShareMode.Shared };
        captureFormat = capture.WaveFormat;
        converter.Reset(captureFormat.SampleRate);
        capture.DataAvailable += (_, args) => Accept(args.Buffer, args.BytesRecorded);
        capture.StartRecording();
        mic = capture;
    }

    void StartWaveIn()
    {
        var capture = new WaveInEvent { WaveFormat = new WaveFormat(16000, 16, 1), BufferMilliseconds = 20 };
        captureFormat = capture.WaveFormat;
        converter.Reset(16000);
        capture.DataAvailable += (_, args) => Accept(args.Buffer, args.BytesRecorded);
        capture.StartRecording();
        mic = capture;
    }

    void Accept(byte[] buffer, int bytes)
    {
        if (MicMuted || bytes <= 0) return;
        lastChunk = DateTime.UtcNow;
        var copy = new byte[bytes];
        Buffer.BlockCopy(buffer, 0, copy, 0, bytes);
        var mono = MicAudio.DecodeMono(copy, bytes, captureFormat);
        resampled.Clear();
        converter.Push(mono, resampled);
        frames.Clear();
        assembler.Push(resampled.ToArray(), frames);
        foreach (var frame in frames) Flush(frame);
    }

    void Flush(byte[] pcm)
    {
        var echo = mode == Mode.Call && Playing;
        var clean = conditioner.Process(pcm, echo);
        meter.Ingest(clean);
        Chunk?.Invoke(clean, meter);
    }

    void EnsureSpeaker()
    {
        if (speaker != null) return;
        playback = new BufferedWaveProvider(playbackFormat) { DiscardOnBufferOverflow = true, BufferDuration = TimeSpan.FromSeconds(8) };
        speaker = new WaveOutEvent { DesiredLatency = 80 };
        speaker.Init(playback);
        speaker.Play();
    }

    public void Dispose()
    {
        StopMic();
        speaker?.Stop();
        speaker?.Dispose();
    }
}
