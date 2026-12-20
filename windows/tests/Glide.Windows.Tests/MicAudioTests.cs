using Glide.Windows;
using NAudio.Wave;
using Xunit;

namespace Glide.Windows.Tests;

public class MicAudioTests
{
    [Fact]
    public void ReadsWasapiFloatStereoAsMono()
    {
        var format = WaveFormat.CreateIeeeFloatWaveFormat(48000, 2);
        var buffer = new byte[8 * 4];
        for (var i = 0; i < 4; i++)
        {
            BitConverter.GetBytes(0.25f).CopyTo(buffer, i * 8);
            BitConverter.GetBytes(0.25f).CopyTo(buffer, i * 8 + 4);
        }
        var mono = MicAudio.DecodeMono(buffer, buffer.Length, format);
        Assert.Equal(4, mono.Length);
        Assert.All(mono, sample => Assert.Equal(0.25f, sample, 3));
    }

    [Fact]
    public void TreatsPlainIeeeFloatAsFloat()
    {
        Assert.True(MicAudio.IsFloat(WaveFormat.CreateIeeeFloatWaveFormat(48000, 2)));
        Assert.False(MicAudio.IsFloat(new WaveFormat(16000, 16, 1)));
    }

    [Fact]
    public void ResamplesFortyEightKilohertzDownToSixteen()
    {
        var converter = new RateConverter();
        converter.Reset(48000);
        var input = Enumerable.Range(0, 480).Select(i => MathF.Sin(i / 10f)).ToArray();
        var output = new List<float>();
        converter.Push(input, output);
        Assert.InRange(output.Count, 150, 170);
    }

    [Fact]
    public void EmitsTwentyMillisecondFrames()
    {
        var assembler = new FrameAssembler();
        var frames = new List<byte[]>();
        assembler.Push(new float[800], frames);
        Assert.Equal(2, frames.Count);
        Assert.All(frames, frame => Assert.Equal(640, frame.Length));
    }
}
