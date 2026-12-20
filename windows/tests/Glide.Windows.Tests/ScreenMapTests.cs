using Glide.Windows;
using Xunit;

namespace Glide.Windows.Tests;

public class ScreenMapTests
{
    [Fact]
    public void ReachesEveryCornerAndEdge()
    {
        foreach (var bounds in new[]
        {
            new Rectangle(0, 0, 1440, 900),
            new Rectangle(-1920, 200, 1920, 1080),
            new Rectangle(1440, -300, 2560, 1440),
        })
        {
            foreach (var dx in new[] { 0, 1, 12, bounds.Width / 2, bounds.Width - 12, bounds.Width - 1 })
            {
                foreach (var dy in new[] { 0, 1, 12, bounds.Height / 2, bounds.Height - 12, bounds.Height - 1 })
                {
                    var real = new Point(bounds.Left + dx, bounds.Top + dy);
                    var seen = ScreenGrabber.Normalize(real, bounds);
                    var back = ScreenGrabber.Point(seen.X, seen.Y, bounds);
                    Assert.True(Math.Abs(back.X - real.X) <= 2 && Math.Abs(back.Y - real.Y) <= 2, $"{real} came back as {back}");
                    Assert.True(bounds.Contains(back));
                }
            }
            Assert.Equal(new Point(bounds.Right - 1, bounds.Bottom - 1), ScreenGrabber.Point(1000, 1000, bounds));
        }
    }

    [Fact]
    public void MapsCoordinatesOnASecondDisplay()
    {
        var bounds = new Rectangle(-1920, 100, 1920, 1080);
        Assert.Equal(new Point(-1920, 100), ScreenGrabber.Point(0, 0, bounds));
        Assert.Equal(new Point(-1, 1179), ScreenGrabber.Point(999, 5000, bounds));
        Assert.Equal((412, 733), ScreenGrabber.Normalize(ScreenGrabber.Point(412, 733, bounds), bounds));
    }
}
