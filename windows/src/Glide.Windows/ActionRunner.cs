using System.Text.Json;

namespace Glide.Windows;

sealed class ActionRunner
{
    public readonly InputDriver Driver = new();
    public Rectangle Bounds = ScreenGrabber.DisplayUnderCursor().Bounds;
    public string LastTyped { get; private set; } = "";

    public static object Declarations() => new[]
    {
        new
        {
            functionDeclarations = new object[]
            {
                Tool("click", "Click the left mouse button at x, y.", true),
                Tool("double_click", "Double-click at x, y.", true),
                Tool("triple_click", "Triple-click at x, y.", true),
                Tool("right_click", "Right-click at x, y.", true),
                Tool("move", "Move the pointer to x, y.", true),
                Tool("scroll", "Scroll under x, y.", false, new { direction = new { type = "STRING" }, amount = new { type = "NUMBER" }, x = new { type = "NUMBER" }, y = new { type = "NUMBER" } }, ["direction"]),
                Tool("type", "Type into the focused field. If x and y are given, click there first.", false, new { text = new { type = "STRING" }, x = new { type = "NUMBER" }, y = new { type = "NUMBER" }, clear_first = new { type = "BOOLEAN" }, press_enter = new { type = "BOOLEAN" } }, ["text"]),
                Tool("press_key", "Press a key such as enter, tab, escape, or an arrow.", false, new { key = new { type = "STRING" }, times = new { type = "NUMBER" } }, ["key"]),
                Tool("hotkey", "Press a shortcut such as ctrl+c.", false, new { keys = new { type = "STRING" } }, ["keys"]),
                Tool("key_down", "Hold a key until key_up.", false, new { key = new { type = "STRING" } }, ["key"]),
                Tool("key_up", "Release a key that key_down is holding.", false, new { key = new { type = "STRING" } }, ["key"]),
                Tool("wait", "Pause while the screen finishes loading.", false, new { seconds = new { type = "NUMBER" } }),
                Tool("look_again", "Take a fresh look at the screen."),
                Tool("save_screenshot", "Save a screenshot on the desktop."),
                Tool("open_app", "Launch a Windows app or bring it forward.", false, new { name = new { type = "STRING" } }, ["name"]),
                Tool("show_desktop", "Show the desktop."),
                Tool("navigate", "Open an http or https address.", false, new { url = new { type = "STRING" } }, ["url"]),
                Tool("go_back", "Go back."),
                Tool("go_forward", "Go forward."),
                Tool("highlight", "Draw a labeled box on screen.", false, new { x = new { type = "NUMBER" }, y = new { type = "NUMBER" }, width = new { type = "NUMBER" }, height = new { type = "NUMBER" }, label = new { type = "STRING" } }, ["x", "y"]),
                Tool("end_call", "End the call when the user says goodbye."),
            },
        },
    };

    static object Tool(string name, string description, bool point = false, object? properties = null, string[]? required = null)
    {
        properties ??= point ? new { x = new { type = "NUMBER" }, y = new { type = "NUMBER" } } : new { };
        required ??= point ? ["x", "y"] : [];
        return new { name, description, behavior = "BLOCKING", parameters = new { type = "OBJECT", properties, required } };
    }

    public async Task<(string Result, bool HangUp)> Run(ModelCall call)
    {
        Bounds = ScreenGrabber.WorkingBounds();
        switch (call.Name)
        {
            case "click": Click(call, MouseButtons.Left, 1); break;
            case "double_click": Click(call, MouseButtons.Left, 2); break;
            case "triple_click": Click(call, MouseButtons.Left, 3); break;
            case "right_click": Click(call, MouseButtons.Right, 1); break;
            case "move": Driver.Move(Point(call)); break;
            case "scroll":
                Driver.Scroll(OptionalPoint(call) ?? Cursor.Position, Text(call, "direction"), (int)(Number(call, "amount") ?? 500));
                break;
            case "type":
                if (call.Args.ContainsKey("x") && call.Args.ContainsKey("y")) Driver.Click(Point(call));
                if (Flag(call, "clear_first")) Driver.Hotkey("ctrl+a");
                LastTyped = Text(call, "text");
                Driver.TypeText(LastTyped);
                if (Flag(call, "press_enter")) Driver.Hotkey("enter");
                break;
            case "press_key":
                for (var i = 0; i < Math.Max(1, (int)(Number(call, "times") ?? 1)); i++) Driver.Hotkey(Text(call, "key"));
                break;
            case "hotkey": Driver.Hotkey(Text(call, "keys")); break;
            case "key_down": Driver.KeyDown(Text(call, "key")); break;
            case "key_up": Driver.KeyUp(Text(call, "key")); break;
            case "wait": await Task.Delay(TimeSpan.FromSeconds(Math.Clamp(Number(call, "seconds") ?? 1, 0.5, 10))); break;
            case "look_again": break;
            case "save_screenshot":
                var shot = ScreenGrabber.Capture();
                var path = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), $"Glide {DateTime.Now:yyyy-MM-dd HH.mm.ss}.jpg");
                await File.WriteAllBytesAsync(path, shot.Jpeg());
                shot.Image.Dispose();
                return ("Saved " + path, false);
            case "open_app": return (Driver.OpenApp(Text(call, "name")), false);
            case "show_desktop": Driver.ShowDesktop(); break;
            case "navigate": return (Driver.OpenUrl(Text(call, "url")), false);
            case "go_back": Driver.Hotkey("alt+left"); break;
            case "go_forward": Driver.Hotkey("alt+right"); break;
            case "highlight":
                Highlight(call);
                break;
            case "end_call": return ("ended", true);
            default: throw new InvalidOperationException("There is no tool called " + call.Name);
        }
        await Task.Delay(350);
        return ("done", false);
    }

    void Highlight(ModelCall call)
    {
        var x = Number(call, "x") ?? 0;
        var y = Number(call, "y") ?? 0;
        var width = Number(call, "width") ?? 80;
        var height = Number(call, "height") ?? 40;
        var origin = ScreenGrabber.Point(x, y, Bounds);
        var corner = ScreenGrabber.Point(x + width, y + height, Bounds);
        CursorOverlay.Current?.Highlight(Rectangle.FromLTRB(origin.X, origin.Y, Math.Max(origin.X + 24, corner.X), Math.Max(origin.Y + 18, corner.Y)), Text(call, "label"));
    }

    void Click(ModelCall call, MouseButtons button, int count) => Driver.Click(Point(call), button, count);

    Point Point(ModelCall call) => ScreenGrabber.Point(Number(call, "x") ?? 0, Number(call, "y") ?? 0, Bounds);

    Point? OptionalPoint(ModelCall call) =>
        call.Args.ContainsKey("x") && call.Args.ContainsKey("y") ? Point(call) : null;

    static string Text(ModelCall call, string name) =>
        call.Args.TryGetValue(name, out var value) ? value.ToString() ?? "" : "";

    static double? Number(ModelCall call, string name)
    {
        if (!call.Args.TryGetValue(name, out var value)) return null;
        if (value.ValueKind == JsonValueKind.Number) return value.GetDouble();
        return double.TryParse(value.ToString(), out var parsed) ? parsed : null;
    }

    static bool Flag(ModelCall call, string name) =>
        call.Args.TryGetValue(name, out var value) && value.ValueKind == JsonValueKind.True;
}
