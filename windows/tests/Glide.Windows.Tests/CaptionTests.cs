using Glide.Windows;
using Xunit;

namespace Glide.Windows.Tests;

public class CaptionTests
{
    [Fact]
    public void CaptionKeepsTheLatestWords()
    {
        var text = string.Join(" ", Enumerable.Range(0, 200).Select(i => "word" + i));
        var tail = CursorOverlay.Tail(text);
        Assert.StartsWith("…word", tail);
        Assert.EndsWith("word199", tail);
        Assert.True(tail.Length <= 281);
    }

    [Fact]
    public void PointerKeepsUpWhenFramesAreDropped()
    {
        static double Left(double fps) => Enumerable.Range(0, (int)(fps / 10)).Aggregate(1.0, (rest, _) => rest * (1 - CursorOverlay.CatchUp(1 / fps)));
        Assert.True(Left(60) < 0.03);
        Assert.True(Math.Abs(Left(60) - Left(20)) < 0.01);
    }
}
