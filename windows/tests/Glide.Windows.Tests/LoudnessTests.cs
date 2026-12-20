using Glide.Windows;
using Xunit;

namespace Glide.Windows.Tests;

public class LoudnessTests
{
    [Fact]
    public void NoticesSpeechOverSilence()
    {
        var meter = new LoudnessMeter();
        bool Hears(double amplitude)
        {
            meter.Ingest(Tone(amplitude));
            return meter.HeardSpeech;
        }

        for (var i = 0; i < 20; i++) Assert.False(Hears(0.001));
        Hears(0.2);
        Assert.True(Hears(0.2));
        Assert.False(Hears(0.001));
    }

    [Fact]
    public void IgnoresASingleClick()
    {
        var meter = new LoudnessMeter();
        for (var i = 0; i < 12; i++) meter.Ingest(Tone(0.001));
        meter.Ingest(Click());
        Assert.False(meter.HeardSpeech);
        meter.Ingest(Tone(0.001));
        Assert.False(meter.HeardSpeech);
    }

    [Fact]
    public void HearsQuietSpeechAfterTheFloorSettles()
    {
        var meter = new LoudnessMeter();
        for (var i = 0; i < 25; i++) meter.Ingest(Tone(0.002));
        meter.Ingest(Speech(0.04));
        meter.Ingest(Speech(0.04));
        meter.Ingest(Speech(0.04));
        Assert.True(meter.HeardSpeech || meter.HeardSound);
    }

    [Fact]
    public void SteadyRoomNoiseIsNotTreatedAsSpeech()
    {
        var meter = new LoudnessMeter();
        for (var i = 0; i < 40; i++) meter.Ingest(Tone(0.012, hz: 180, samples: 320));
        Assert.False(meter.HeardSpeech);
        Assert.False(meter.HeardSound);
        meter.Ingest(Speech(0.12, samples: 320));
        meter.Ingest(Speech(0.12, samples: 320));
        meter.Ingest(Speech(0.12, samples: 320));
        Assert.True(meter.HeardSound);
    }

    internal static byte[] Tone(double amplitude, double hz = 220, int samples = 1600)
    {
        var data = new byte[samples * 2];
        for (var i = 0; i < samples; i++)
        {
            var sample = (short)Math.Clamp(Math.Sin(2 * Math.PI * hz * i / 16000.0) * amplitude * 32767, short.MinValue, short.MaxValue);
            data[i * 2] = (byte)(sample & 0xFF);
            data[i * 2 + 1] = (byte)((sample >> 8) & 0xFF);
        }
        return data;
    }

    static byte[] Speech(double amplitude, int samples = 640)
    {
        var data = new byte[samples * 2];
        for (var i = 0; i < samples; i++)
        {
            var t = i / 16000.0;
            var value = 0.55 * Math.Sin(2 * Math.PI * 180 * t)
                + 0.30 * Math.Sin(2 * Math.PI * 420 * t)
                + 0.15 * Math.Sin(2 * Math.PI * 980 * t);
            var sample = (short)Math.Clamp(value * amplitude * 32767, short.MinValue, short.MaxValue);
            data[i * 2] = (byte)(sample & 0xFF);
            data[i * 2 + 1] = (byte)((sample >> 8) & 0xFF);
        }
        return data;
    }

    static byte[] Click(int samples = 640)
    {
        var data = new byte[samples * 2];
        data[0] = 0xFF;
        data[1] = 0x7F;
        return data;
    }
}
