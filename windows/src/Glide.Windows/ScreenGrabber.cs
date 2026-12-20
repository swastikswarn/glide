using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace Glide.Windows;

sealed class ScreenShot
{
    public required Rectangle Bounds { get; init; }
    public required Bitmap Image { get; init; }

    public byte[] Jpeg()
    {
        using var stream = new MemoryStream();
        var codec = ImageCodecInfo.GetImageEncoders().First(item => item.MimeType == "image/jpeg");
        using var parameters = new EncoderParameters(1);
        parameters.Param[0] = new EncoderParameter(Encoder.Quality, 75L);
        Image.Save(stream, codec, parameters);
        return stream.ToArray();
    }
}

static class ScreenGrabber
{
    public const int Scale = 999;
    public static Rectangle LastBounds { get; private set; }

    public static Screen DisplayUnderCursor()
    {
        var cursor = Cursor.Position;
        return Screen.FromPoint(cursor);
    }

    public static Rectangle PhysicalBounds(Screen? screen = null)
    {
        screen ??= DisplayUnderCursor();
        var probe = new POINT
        {
            X = screen.Bounds.Left + Math.Max(1, screen.Bounds.Width / 2),
            Y = screen.Bounds.Top + Math.Max(1, screen.Bounds.Height / 2),
        };
        var monitor = MonitorFromPoint(probe, 2);
        var info = new MONITORINFO { cbSize = Marshal.SizeOf<MONITORINFO>() };
        if (monitor != IntPtr.Zero && GetMonitorInfo(monitor, ref info))
        {
            return Rectangle.FromLTRB(info.rcMonitor.Left, info.rcMonitor.Top, info.rcMonitor.Right, info.rcMonitor.Bottom);
        }
        return screen.Bounds;
    }

    public static Rectangle WorkingBounds()
    {
        if (LastBounds.Width > 0 && LastBounds.Height > 0) return LastBounds;
        return PhysicalBounds();
    }

    public static ScreenShot Capture(Screen? screen = null)
    {
        var bounds = PhysicalBounds(screen);
        LastBounds = bounds;
        var bitmap = new Bitmap(Math.Max(1, bounds.Width), Math.Max(1, bounds.Height));
        using (var graphics = Graphics.FromImage(bitmap))
        {
            graphics.CopyFromScreen(bounds.Location, System.Drawing.Point.Empty, bounds.Size, CopyPixelOperation.SourceCopy);
        }
        var maxSide = 1536;
        if (Math.Max(bitmap.Width, bitmap.Height) > maxSide)
        {
            var scale = maxSide / (double)Math.Max(bitmap.Width, bitmap.Height);
            var resized = new Bitmap(Math.Max(1, (int)(bitmap.Width * scale)), Math.Max(1, (int)(bitmap.Height * scale)));
            using var draw = Graphics.FromImage(resized);
            draw.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
            draw.DrawImage(bitmap, 0, 0, resized.Width, resized.Height);
            bitmap.Dispose();
            bitmap = resized;
        }
        return new ScreenShot { Bounds = bounds, Image = bitmap };
    }

    public static Point Point(double x, double y, Rectangle bounds)
    {
        var nx = Math.Clamp(x, 0, Scale) / Scale;
        var ny = Math.Clamp(y, 0, Scale) / Scale;
        return new Point(
            bounds.Left + (int)Math.Round(nx * Math.Max(1, bounds.Width - 1)),
            bounds.Top + (int)Math.Round(ny * Math.Max(1, bounds.Height - 1)));
    }

    public static (int X, int Y) Normalize(Point point, Rectangle bounds)
    {
        var x = (int)Math.Round((point.X - bounds.Left) / (double)Math.Max(1, bounds.Width - 1) * Scale);
        var y = (int)Math.Round((point.Y - bounds.Top) / (double)Math.Max(1, bounds.Height - 1) * Scale);
        return (Math.Clamp(x, 0, Scale), Math.Clamp(y, 0, Scale));
    }

    [StructLayout(LayoutKind.Sequential)]
    struct POINT
    {
        public int X, Y;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct MONITORINFO
    {
        public int cbSize;
        public RECT rcMonitor;
        public RECT rcWork;
        public uint dwFlags;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct RECT
    {
        public int Left, Top, Right, Bottom;
    }

    [DllImport("user32.dll")] static extern IntPtr MonitorFromPoint(POINT pt, uint flags);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFO info);
}
