using NAudio.Wave;

namespace Glide.Windows;

static class MicAudio
{
    public static readonly Guid IeeeFloatSubFormat = new("00000003-0000-0010-8000-00aa00389b71");
    public static readonly Guid PcmSubFormat = new("00000001-0000-0010-8000-00aa00389b71");

    public static bool IsFloat(WaveFormat format)
    {
        if (format.Encoding == WaveFormatEncoding.IeeeFloat) return true;
        if (format is WaveFormatExtensible extensible) return extensible.SubFormat == IeeeFloatSubFormat;
        return format.BitsPerSample == 32 && format.Encoding != WaveFormatEncoding.Pcm;
    }

    public static float[] DecodeMono(byte[] buffer, int bytes, WaveFormat format)
    {
        var channels = Math.Max(1, format.Channels);
        var bits = format.BitsPerSample;
        var floating = IsFloat(format);
        var width = Math.Max(1, bits / 8);
        var frames = bytes / (width * channels);
        if (frames <= 0) return [];

        var left = new float[frames];
        var right = channels > 1 ? new float[frames] : null;
        double leftEnergy = 0, rightEnergy = 0;
        for (var i = 0; i < frames; i++)
        {
            left[i] = ReadSample(buffer, (i * channels) * width, bits, floating);
            leftEnergy += left[i] * left[i];
            if (right != null)
            {
                right[i] = ReadSample(buffer, (i * channels + 1) * width, bits, floating);
                rightEnergy += right[i] * right[i];
            }
        }

        if (right == null) return left;
        if (rightEnergy > leftEnergy * 1.8) return right;
        if (leftEnergy > rightEnergy * 1.8) return left;
        var mono = new float[frames];
        for (var i = 0; i < frames; i++) mono[i] = 0.5f * (left[i] + right[i]);
        return mono;
    }

    public static byte[] ToPcm16(ReadOnlySpan<float> samples)
    {
        var pcm = new byte[samples.Length * 2];
        for (var i = 0; i < samples.Length; i++)
        {
            var value = (short)Math.Clamp(Math.Round(samples[i] * 32767f), short.MinValue, short.MaxValue);
            pcm[i * 2] = (byte)(value & 0xFF);
            pcm[i * 2 + 1] = (byte)((value >> 8) & 0xFF);
        }
        return pcm;
    }

    static float ReadSample(byte[] buffer, int offset, int bits, bool floating)
    {
        if (floating) return BitConverter.ToSingle(buffer, offset);
        return bits switch
        {
            8 => (buffer[offset] - 128) / 128f,
            24 => (((buffer[offset + 2] << 24) | (buffer[offset + 1] << 16) | (buffer[offset] << 8)) >> 8) / 8388608f,
            32 => BitConverter.ToInt32(buffer, offset) / 2147483648f,
            _ => BitConverter.ToInt16(buffer, offset) / 32768f,
        };
    }
}

sealed class RateConverter
{
    readonly List<float> pending = [];
    double position;
    int sourceRate = 16000;

    public void Reset(int rate)
    {
        sourceRate = Math.Max(1, rate);
        pending.Clear();
        position = 0;
    }

    public void Push(ReadOnlySpan<float> input, List<float> output)
    {
        foreach (var sample in input) pending.Add(sample);
        if (sourceRate == 16000)
        {
            output.AddRange(pending);
            pending.Clear();
            return;
        }

        var step = sourceRate / 16000.0;
        while (position + 1 < pending.Count)
        {
            var index = (int)position;
            var frac = (float)(position - index);
            var a = pending[index];
            var b = pending[index + 1];
            output.Add(a + (b - a) * frac);
            position += step;
        }
        var drop = Math.Max(0, (int)position - 1);
        if (drop > 0)
        {
            pending.RemoveRange(0, Math.Min(drop, pending.Count));
            position -= drop;
        }
    }
}

sealed class FrameAssembler
{
    readonly List<float> pending = [];
    public const int FrameSamples = 320;

    public void Push(ReadOnlySpan<float> input, List<byte[]> frames)
    {
        foreach (var sample in input) pending.Add(sample);
        while (pending.Count >= FrameSamples)
        {
            frames.Add(MicAudio.ToPcm16(CollectionsMarshalSpan(pending, FrameSamples)));
            pending.RemoveRange(0, FrameSamples);
        }
    }

    static float[] CollectionsMarshalSpan(List<float> pending, int count)
    {
        var frame = new float[count];
        pending.CopyTo(0, frame, 0, count);
        return frame;
    }
}
