namespace Glide.Windows;

struct LoudnessMeter
{
    public float Level { get; private set; }
    public float NoiseFloor { get; private set; } = 0.004f;
    float prev;
    double voicedFor;
    double hangover;
    public bool HeardSound { get; private set; }
    public bool HeardSpeech { get; private set; }

    public LoudnessMeter() { }

    public void Ingest(byte[] pcm)
    {
        var samples = pcm.Length / 2;
        if (samples == 0) return;

        double energy = 0;
        var peak = 0f;
        var crossings = 0;
        var last = prev;
        for (var i = 0; i < samples; i++)
        {
            var sample = BitConverter.ToInt16(pcm, i * 2) / 32768f;
            energy += sample * sample;
            peak = Math.Max(peak, Math.Abs(sample));
            if (last != 0 && Math.Sign(sample) != Math.Sign(last) && Math.Abs(sample) > 0.002f) crossings++;
            last = sample;
        }
        prev = last;

        var seconds = samples / 16000.0;
        Level = (float)Math.Sqrt(energy / samples);
        var zcr = crossings / (float)samples;
        var crest = Level > 0.0001f ? peak / Level : 0;
        var click = crest > 12 && seconds <= 0.05;
        var hiss = zcr > 0.45f;
        var floor = Math.Max(NoiseFloor, 0.0012f);
        var snr = Level / floor;
        var loudEnough = Level > 0.0065f;
        var aboveNoise = snr >= 2.4f && Level > floor + 0.0035f;
        var speakingNow = !click && !hiss && loudEnough && aboveNoise;

        if (speakingNow)
        {
            voicedFor += seconds;
            hangover = 0.35;
        }
        else
        {
            hangover = Math.Max(0, hangover - seconds);
            if (hangover <= 0) voicedFor = 0;
        }

        HeardSound = speakingNow || hangover > 0;
        HeardSpeech = speakingNow && voicedFor >= 0.08;

        if (!speakingNow)
        {
            var rate = Level < NoiseFloor ? 0.35f : 0.04f;
            NoiseFloor += (Level - NoiseFloor) * (float)Math.Min(1, seconds / rate);
            NoiseFloor = Math.Clamp(NoiseFloor, 0.0008f, 0.08f);
        }
        else
        {
            NoiseFloor = Math.Min(NoiseFloor, Math.Max(0.0012f, Level * 0.35f));
        }
    }
}

sealed class MicConditioner
{
    float hpX, hpY;
    float gain = 2.2f;

    public byte[] Process(byte[] pcm, bool hush)
    {
        if (hush) return new byte[pcm.Length];
        var samples = pcm.Length / 2;
        if (samples == 0) return pcm;

        var filtered = new float[samples];
        double energy = 0;
        for (var i = 0; i < samples; i++)
        {
            var sample = BitConverter.ToInt16(pcm, i * 2) / 32768f;
            var high = sample - hpX + 0.95f * hpY;
            hpX = sample;
            hpY = high;
            filtered[i] = high;
            energy += high * high;
        }

        var rms = (float)Math.Sqrt(energy / samples);
        if (rms > 0.012f)
        {
            var target = Math.Clamp(0.11f / rms, 0.9f, 6.5f);
            gain += (target - gain) * 0.18f;
        }
        else
        {
            gain += (1.3f - gain) * 0.05f;
        }

        var output = new byte[pcm.Length];
        for (var i = 0; i < samples; i++)
        {
            var boosted = Math.Clamp(filtered[i] * gain, -0.95f, 0.95f);
            var value = (short)Math.Round(boosted * 32767);
            output[i * 2] = (byte)(value & 0xFF);
            output[i * 2 + 1] = (byte)((value >> 8) & 0xFF);
        }
        return output;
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
