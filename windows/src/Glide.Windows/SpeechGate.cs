namespace Glide.Windows;

struct LoudnessMeter
{
    public float Level { get; private set; }
    float floor = 0.005f;
    double voicedFor;
    public bool HeardSound { get; private set; }
    public bool HeardSpeech { get; private set; }

    public LoudnessMeter() { }

    public void Ingest(byte[] pcm)
    {
        var samples = pcm.Length / 2;
        if (samples == 0) return;
        double energy = 0;
        for (var i = 0; i < samples; i++)
        {
            var sample = BitConverter.ToInt16(pcm, i * 2) / 32768f;
            energy += sample * sample;
        }
        var seconds = samples / 16000.0;
        Level = (float)Math.Sqrt(energy / samples);
        HeardSound = Level > Math.Max(0.0025f, floor * 2);
        voicedFor = Level > Math.Max(0.008f, floor * 3) ? voicedFor + seconds : 0;
        HeardSpeech = voicedFor >= 0.15;
        floor = Level < floor ? Level : floor + (Level - floor) * (float)Math.Min(1, seconds * 0.1);
    }
}

sealed class SpeechWindow
{
    public enum Kind { Send, Close, Ping, Idle }

    public readonly record struct Step(Kind Kind, List<byte[]>? Chunks = null);

    const double Preroll = 0.5;
    const double Hangover = 2.0;
    const double PingEvery = 60.0;

    readonly List<byte[]> held = [];
    double heldSeconds;
    double quietSeconds;
    public bool Open { get; private set; }

    public Step Take(byte[] chunk, bool sound)
    {
        var seconds = (chunk.Length / 2) / 16000.0;
        quietSeconds = sound ? 0 : quietSeconds + seconds;
        if (Open)
        {
            if (quietSeconds < Hangover) return new Step(Kind.Send, [chunk]);
            Open = false;
            quietSeconds = 0;
            return new Step(Kind.Close);
        }
        held.Add(chunk);
        heldSeconds += seconds;
        while (heldSeconds > Preroll && held.Count > 1)
        {
            heldSeconds -= (held[0].Length / 2) / 16000.0;
            held.RemoveAt(0);
        }
        if (sound)
        {
            var send = held.ToList();
            held.Clear();
            heldSeconds = 0;
            Open = true;
            return new Step(Kind.Send, send);
        }
        if (quietSeconds >= PingEvery)
        {
            quietSeconds = 0;
            return new Step(Kind.Ping);
        }
        return new Step(Kind.Idle);
    }
}
