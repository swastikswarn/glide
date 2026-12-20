using NAudio.Wave;

namespace Glide.Windows;

sealed class VoiceEngine : IDisposable
{
    readonly WaveFormat captureFormat = new(16000, 16, 1);
    readonly WaveFormat playbackFormat = new(24000, 16, 1);
    WaveInEvent? mic;
    WaveOutEvent? speaker;
    BufferedWaveProvider? playback;
    public event Action<byte[], LoudnessMeter>? Chunk;
    LoudnessMeter meter = new();
    public bool MicMuted { get; set; }
    public bool Playing => playback?.BufferedBytes > 0;

    public void StartMic()
    {
        StopMic();
        mic = new WaveInEvent { WaveFormat = captureFormat, BufferMilliseconds = 40 };
        mic.DataAvailable += (_, args) =>
        {
            if (MicMuted || args.BytesRecorded == 0) return;
            var pcm = new byte[args.BytesRecorded];
            Buffer.BlockCopy(args.Buffer, 0, pcm, 0, args.BytesRecorded);
            meter.Ingest(pcm);
            Chunk?.Invoke(pcm, meter);
        };
        mic.StartRecording();
    }

    public void StopMic()
    {
        if (mic == null) return;
        mic.StopRecording();
        mic.Dispose();
        mic = null;
    }

    public void Play(byte[] pcm)
    {
        EnsureSpeaker();
        playback!.AddSamples(pcm, 0, pcm.Length);
    }

    public void Hush()
    {
        playback?.ClearBuffer();
    }

    void EnsureSpeaker()
    {
        if (speaker != null) return;
        playback = new BufferedWaveProvider(playbackFormat) { DiscardOnBufferOverflow = true, BufferDuration = TimeSpan.FromSeconds(8) };
        speaker = new WaveOutEvent();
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
