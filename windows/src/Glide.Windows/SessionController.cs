namespace Glide.Windows;

sealed class SessionController : IDisposable
{
    readonly VoiceEngine voice = new();
    readonly ActionRunner actions = new();
    readonly GeminiLive socket = new();
    readonly System.Windows.Forms.Timer frameTimer = new() { Interval = 1000 };
    SpeechWindow window = new();
    LoudnessMeter meter = new();
    string heard = "";
    string said = "";
    string? resume;
    bool live;
    bool working;
    bool connecting;
    DateTime lastSpeech = DateTime.MinValue;
    public bool MicMuted { get; private set; }
    public bool OnCall => live || working || connecting;
    public PointerMood Mood { get; private set; } = PointerMood.Offline;
    public float Level { get; private set; }
    public event Action<string, bool>? Status;
    public event Action? Pointer;
    public event Action<string>? Failed;

    public SessionController()
    {
        voice.Chunk += OnChunk;
        socket.Event += OnSocket;
        frameTimer.Tick += async (_, _) => await SendFrame();
    }

    public async Task Start()
    {
        var key = Preferences.ApiKey;
        if (key == null) return;
        Stop();
        connecting = true;
        Status?.Invoke("Connecting…", false);
        try
        {
            voice.StartMic();
        }
        catch (Exception error)
        {
            Failed?.Invoke("Microphone problem: " + error.Message + " Allow the microphone in Windows Settings > Privacy > Microphone.");
            return;
        }
        await socket.Connect(key, Preferences.SpeaksReplies, ActionRunner.Declarations(), resume);
    }

    public void Stop()
    {
        live = false;
        working = false;
        connecting = false;
        frameTimer.Stop();
        voice.StopMic();
        voice.Hush();
        actions.Driver.ReleaseAll();
        RefreshMood();
        Status?.Invoke("Disconnected", false);
    }

    public void ToggleMic()
    {
        MicMuted = !MicMuted;
        voice.MicMuted = MicMuted;
        Status?.Invoke(MicMuted ? "Mic off" : live ? "Listening" : "Disconnected", live && !MicMuted);
    }

    public async Task Submit(string text)
    {
        heard = text;
        await socket.SendText(text);
    }

    public void UserStopped()
    {
        if (!working) return;
        working = false;
        actions.Driver.ReleaseAll();
        _ = socket.SendText("The user stopped you. Stop, leave the screen alone, and wait.");
        Status?.Invoke(live ? "Listening" : "Disconnected", live);
    }

    void OnChunk(byte[] pcm, LoudnessMeter next)
    {
        meter = next;
        Level = Math.Clamp(meter.Level * 8f, 0, 1);
        if (meter.HeardSpeech) lastSpeech = DateTime.UtcNow;
        var previous = Mood;
        RefreshMood();
        if (Mood != previous || Mood == PointerMood.Hearing) Pointer?.Invoke();
        if (!live || MicMuted) return;
        var step = window.Take(pcm, meter.HeardSound);
        if (socket.InputHeld) return;
        switch (step.Kind)
        {
            case SpeechWindow.Kind.Send:
                foreach (var chunk in step.Chunks ?? []) _ = socket.SendAudio(chunk);
                break;
            case SpeechWindow.Kind.Close:
                _ = socket.EndAudio();
                break;
            case SpeechWindow.Kind.Ping:
                _ = socket.SendAudio(new byte[3200]);
                _ = socket.EndAudio();
                break;
        }
        if (meter.HeardSpeech) _ = SendFrame();
    }

    async void OnSocket(SocketEvent ev)
    {
        switch (ev)
        {
            case SocketEvent.Ready:
                connecting = false;
                live = true;
                RefreshMood();
                frameTimer.Start();
                Status?.Invoke(MicMuted ? "Mic off" : "Listening", !MicMuted);
                await SendFrame();
                break;
            case SocketEvent.Audio(var pcm):
                if (Preferences.SpeaksReplies) voice.Play(pcm);
                break;
            case SocketEvent.Heard(var text):
                heard = text;
                break;
            case SocketEvent.Spoken(var text):
                said += text;
                break;
            case SocketEvent.Calls(var calls):
                await RunCalls(calls);
                break;
            case SocketEvent.Resume(var handle):
                resume = handle;
                break;
            case SocketEvent.Closed(var message, var needsUser):
                connecting = false;
                live = false;
                RefreshMood();
                Status?.Invoke(message, false);
                if (needsUser) Failed?.Invoke(message);
                else _ = Reconnect();
                break;
            case SocketEvent.TurnDone:
                said = "";
                break;
        }
    }

    async Task RunCalls(List<ModelCall> calls)
    {
        working = true;
        RefreshMood();
        Status?.Invoke("Working", true);
        Pointer?.Invoke();
        var replies = new List<ModelReply>();
        var hangUp = false;
        foreach (var call in calls)
        {
            try
            {
                var (result, ended) = await actions.Run(call);
                hangUp |= ended;
                var shot = ScreenGrabber.Capture();
                var body = new Dictionary<string, object?>
                {
                    ["result"] = result,
                    ["user_said"] = heard,
                    ["screen"] = UiTree.Read(shot.Bounds),
                    ["typed_text_still_in_field"] = false,
                };
                replies.Add(new ModelReply { Id = call.Id, Name = call.Name, Body = body, Screenshot = shot.Jpeg() });
                shot.Image.Dispose();
            }
            catch (Exception error)
            {
                replies.Add(new ModelReply
                {
                    Id = call.Id,
                    Name = call.Name,
                    Body = new Dictionary<string, object?> { ["result"] = error.Message, ["user_said"] = heard },
                });
            }
        }
        socket.InputHeld = false;
        await socket.SendReplies(replies);
        working = false;
        RefreshMood();
        if (hangUp) Stop();
        else Status?.Invoke(MicMuted ? "Mic off" : "Listening", live && !MicMuted);
    }

    void RefreshMood()
    {
        if (!live) Mood = PointerMood.Offline;
        else if (working) Mood = PointerMood.Working;
        else if ((DateTime.UtcNow - lastSpeech).TotalSeconds < 0.6) Mood = PointerMood.Hearing;
        else Mood = PointerMood.Listening;
    }

    async Task SendFrame()
    {
        if (!live || working || socket.InputHeld) return;
        try
        {
            var shot = ScreenGrabber.Capture();
            await socket.SendFrame(shot.Jpeg());
            shot.Image.Dispose();
        }
        catch { }
    }

    async Task Reconnect()
    {
        await Task.Delay(1200);
        if (Preferences.ApiKey != null) await Start();
    }

    public void Dispose()
    {
        Stop();
        voice.Dispose();
        socket.Dispose();
        frameTimer.Dispose();
    }
}
