using Glide.Windows;
using Xunit;

namespace Glide.Windows.Tests;

public class SpeechWindowTests
{
    static readonly byte[] Chunk = new byte[3200];

    [Fact]
    public void SendsSoundWithItsLeadInAndStopsAfterSilence()
    {
        var window = new SpeechWindow();
        for (var i = 0; i < 50; i++) Assert.Equal(SpeechWindow.Kind.Idle, window.Take(Chunk, false).Kind);

        var first = window.Take(Chunk, true);
        Assert.Equal(SpeechWindow.Kind.Send, first.Kind);
        Assert.Equal(5, first.Chunks!.Count);

        for (var i = 0; i < 15; i++) Assert.Equal(SpeechWindow.Kind.Send, window.Take(Chunk, false).Kind);
        Assert.Equal(SpeechWindow.Kind.Send, window.Take(Chunk, true).Kind);
        for (var i = 0; i < 19; i++) Assert.Equal(SpeechWindow.Kind.Send, window.Take(Chunk, false).Kind);
        Assert.Equal(SpeechWindow.Kind.Close, window.Take(Chunk, false).Kind);
        Assert.Equal(SpeechWindow.Kind.Idle, window.Take(Chunk, false).Kind);
    }

    [Fact]
    public void KeepsAnIdleSessionAlive()
    {
        var window = new SpeechWindow();
        var actions = Enumerable.Range(0, 1500).Select(_ => window.Take(Chunk, false).Kind).ToList();
        Assert.Equal(2, actions.Count(kind => kind == SpeechWindow.Kind.Ping));
        Assert.All(actions.Where(kind => kind != SpeechWindow.Kind.Ping), kind => Assert.Equal(SpeechWindow.Kind.Idle, kind));
    }

    [Fact]
    public void HearsTheNextSentenceAfterAPause()
    {
        var window = new SpeechWindow();
        Assert.NotEqual(SpeechWindow.Kind.Idle, window.Take(Chunk, true).Kind);
        for (var i = 0; i < 19; i++) window.Take(Chunk, false);
        Assert.Equal(SpeechWindow.Kind.Close, window.Take(Chunk, false).Kind);
        Assert.False(window.Open);
        Assert.Equal(SpeechWindow.Kind.Send, window.Take(Chunk, true).Kind);
        Assert.True(window.Open);
    }
}
