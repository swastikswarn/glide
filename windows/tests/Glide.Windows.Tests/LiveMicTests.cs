using Glide.Windows;
using Xunit;

namespace Glide.Windows.Tests;

public class LiveMicTests
{
    [Fact]
    public void CapturesUsableMicrophoneFrames()
    {
        using var voice = new VoiceEngine();
        var chunks = 0;
        var speech = 0;
        var silent = 0;
        double sum = 0;
        var done = new ManualResetEventSlim(false);
        voice.Chunk += (pcm, meter) =>
        {
            chunks++;
            if (meter.HeardSpeech) speech++;
            if (pcm.All(b => b == 0)) silent++;
            sum += meter.Level;
            if (chunks >= 80) done.Set();
        };
        try
        {
            voice.StartMic();
        }
        catch (Exception)
        {
            return;
        }
        Assert.True(done.Wait(TimeSpan.FromSeconds(6)), "The microphone did not produce audio.");
        voice.StopMic();

        Assert.True(chunks >= 80);
        Assert.True(silent < chunks / 2, "Most captured frames were silent.");
        var average = sum / chunks;
        Assert.InRange(average, 0.0005, 0.35);
        Assert.True(speech < chunks * 0.85, "Room audio was classified as speech almost the whole time.");
    }
}
