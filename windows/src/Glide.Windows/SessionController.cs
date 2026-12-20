namespace Glide.Windows;

enum SessionPhase { Idle, HungUp, Connecting, Live, Failed }

sealed class SessionController : IDisposable
{
    readonly VoiceEngine voice = new();
    readonly ActionRunner actions = new();
    readonly GeminiLive socket = new();
    readonly WakePhrase wake = new();
    readonly CallSpeech speech = new();
    readonly System.Windows.Forms.Timer frameTimer = new() { Interval = 1000 };
    readonly System.Windows.Forms.Timer micWatch = new() { Interval = 1000 };
    SpeechWindow window = new();
    LoudnessMeter meter = new();
    readonly List<SpeechWindow.Step> pending = [];
    readonly MemoryStream outbound = new();
    string heard = "";
    string localHeard = "";
    DateTime lastGeminiHeard = DateTime.MinValue;
    DateTime lastLocalFinal = DateTime.MinValue;
    string said = "";
    string? resume;
    bool working;
    bool wokenByName;
    bool heardFresh = true;
    bool saidFresh = true;
    DateTime lastSpeech = DateTime.MinValue;
    public SessionPhase Phase { get; private set; } = SessionPhase.Idle;
    public bool MicMuted { get; private set; }
    public bool OnCall => Phase is SessionPhase.Live or SessionPhase.Connecting;
    public bool Waiting => Phase is SessionPhase.HungUp or SessionPhase.Failed or SessionPhase.Idle;
    public PointerMood Mood { get; private set; } = PointerMood.Offline;
    public float Level { get; private set; }
    public string StatusText { get; private set; } = "Disconnected";
    public event Action<string, bool>? Status;
    public event Action? Pointer;
    public event Action<string>? Failed;
    public event Action<string>? Caption;
    public event Action? CaptionCleared;

    public SessionController()
    {
        voice.Chunk += OnChunk;
        socket.Event += OnSocket;
        wake.Woke += AnswerWake;
        speech.Partial += text =>
        {
            localHeard = text;
            Caption?.Invoke(text);
            Status?.Invoke(text, Phase == SessionPhase.Live);
        };
        speech.Final += OnLocalFinal;
        frameTimer.Tick += async (_, _) => await SendFrame();
        micWatch.Tick += (_, _) => RecoverMic();
    }

    public async Task Start()
    {
        var key = Preferences.ApiKey;
        if (key == null) return;
        Stop(listen: false);
        Phase = SessionPhase.Connecting;
        Publish("Connecting…", false);
        try
        {
            voice.StartMic(VoiceEngine.Mode.Call);
        }
        catch (Exception error)
        {
            Fail("Microphone problem: " + error.Message + " Allow the microphone in Windows Settings > Privacy > Microphone.");
            return;
        }
        micWatch.Start();
        speech.Start();
        await socket.Connect(key, Preferences.SpeaksReplies, ActionRunner.Declarations(), resume);
    }

    public void HangUp()
    {
        Stop(listen: true);
        Phase = SessionPhase.HungUp;
        Publish(Preferences.ListensForName ? "Say “Hey Glide”" : "Disconnected", false);
        ListenForName();
    }

    public void Stop() => Stop(listen: false);

    void Stop(bool listen)
    {
        working = false;
        frameTimer.Stop();
        micWatch.Stop();
        voice.StopMic();
        voice.Hush();
        socket.Close();
        actions.Driver.ReleaseAll();
        wake.Reset();
        speech.Stop();
        window = new SpeechWindow();
        pending.Clear();
        outbound.SetLength(0);
        localHeard = "";
        wokenByName = false;
        heardFresh = true;
        saidFresh = true;
        if (!listen)
        {
            Phase = SessionPhase.Idle;
            resume = null;
        }
        RefreshMood();
        CaptionCleared?.Invoke();
        if (!listen) Publish("Disconnected", false);
    }

    public void ToggleMic()
    {
        if (!OnCall)
        {
            _ = Start();
            return;
        }
        MicMuted = !MicMuted;
        voice.MicMuted = MicMuted;
        if (MicMuted)
        {
            voice.StopMic();
            window = new SpeechWindow();
            _ = socket.EndAudio();
        }
        else
        {
            try { voice.StartMic(VoiceEngine.Mode.Call); } catch { }
        }
        Publish(MicMuted ? "Mic off" : Phase == SessionPhase.Live ? "Listening" : StatusText, Phase == SessionPhase.Live && !MicMuted);
    }

    public async Task Submit(string text)
    {
        if (!OnCall) await Start();
        heard = text;
        voice.Hush();
        Caption?.Invoke(text);
        await socket.SendText(text);
    }

    public void UserStopped()
    {
        if (!working && !voice.Playing) return;
        working = false;
        actions.Driver.ReleaseAll();
        voice.Hush();
        CaptionCleared?.Invoke();
        _ = socket.SendText("The user stopped you. Stop, leave the screen alone, and wait.");
        Publish(Phase == SessionPhase.Live ? (MicMuted ? "Mic off" : "Listening") : StatusText, Phase == SessionPhase.Live && !MicMuted);
    }

    public void WakeSettingChanged()
    {
        if (Waiting) ListenForName();
    }

    void ListenForName()
    {
        wake.Reset();
        if (!Preferences.ListensForName)
        {
            voice.StopMic();
            return;
        }
        wake.Start();
        try { voice.StartMic(VoiceEngine.Mode.NameOnly); }
        catch { }
    }

    void AnswerWake(List<byte[]> spoken)
    {
        if (!Waiting) return;
        window = wake.Window;
        wokenByName = true;
        _ = StartAfterWake(spoken);
    }

    async Task StartAfterWake(List<byte[]> spoken)
    {
        await Start();
        wokenByName = true;
        pending.Add(new SpeechWindow.Step(SpeechWindow.Kind.Send, spoken));
        if (!window.Open)
        {
            pending.Add(new SpeechWindow.Step(SpeechWindow.Kind.Send, [new byte[32000]]));
            pending.Add(new SpeechWindow.Step(SpeechWindow.Kind.Close));
        }
        if (Phase == SessionPhase.Live)
        {
            var waiting = pending.ToList();
            pending.Clear();
            foreach (var step in waiting) Transmit(step);
        }
    }

    void OnChunk(byte[] pcm, LoudnessMeter next)
    {
        meter = next;
        Level = voice.Loudness;
        if (meter.HeardSpeech) lastSpeech = DateTime.UtcNow;
        var previous = Mood;
        RefreshMood();
        if (Mood != previous || Mood == PointerMood.Hearing) Pointer?.Invoke();

        if (Waiting)
        {
            wake.Hear(pcm, meter.HeardSound);
            return;
        }
        if (Phase is not (SessionPhase.Live or SessionPhase.Connecting) || MicMuted) return;
        speech.Hear(pcm);
        outbound.Write(pcm, 0, pcm.Length);
        if (outbound.Length < 3200) return;
        var packet = outbound.ToArray();
        outbound.SetLength(0);
        var step = new SpeechWindow.Step(SpeechWindow.Kind.Send, [packet]);
        if (Phase != SessionPhase.Live || pending.Count > 0)
        {
            if (pending.Count < 300) pending.Add(step);
            return;
        }
        if (socket.InputHeld) return;
        Transmit(step);
        if (meter.HeardSpeech) _ = SendFrame();
    }

    async void OnSocket(SocketEvent ev)
    {
        switch (ev)
        {
            case SocketEvent.Ready:
                Phase = SessionPhase.Live;
                RefreshMood();
                frameTimer.Start();
                Publish(MicMuted ? "Mic off" : "Listening", !MicMuted);
                Caption?.Invoke("Ready. Just talk to me. Esc stops me.");
                await SendFrame();
                if (wokenByName && !wake.HeardMore)
                    _ = socket.SendText("(The user called you by your name and is waiting. Say exactly \"Yes?\" and nothing else.)");
                wokenByName = false;
                wake.Reset();
                if (pending.Count > 0)
                {
                    var waiting = pending.ToList();
                    pending.Clear();
                    foreach (var step in waiting) Transmit(step);
                }
                break;
            case SocketEvent.Audio(var pcm):
                if (Preferences.SpeaksReplies) voice.Play(pcm);
                break;
            case SocketEvent.Heard(var text):
                heard = heardFresh ? text : heard + text;
                heardFresh = false;
                lastGeminiHeard = DateTime.UtcNow;
                if (!string.IsNullOrWhiteSpace(heard))
                {
                    Caption?.Invoke(heard);
                    Status?.Invoke(heard, true);
                }
                break;
            case SocketEvent.Spoken(var text):
                said = saidFresh ? text : said + text;
                saidFresh = false;
                heardFresh = true;
                if (!Preferences.SpeaksReplies && !string.IsNullOrWhiteSpace(said)) Caption?.Invoke(said);
                break;
            case SocketEvent.Interrupted:
                voice.Hush();
                CaptionCleared?.Invoke();
                break;
            case SocketEvent.Calls(var calls):
                await RunCalls(calls);
                break;
            case SocketEvent.CallsCancelled:
                working = false;
                actions.Driver.ReleaseAll();
                socket.InputHeld = false;
                break;
            case SocketEvent.Resume(var handle):
                resume = handle;
                break;
            case SocketEvent.GoAway:
                _ = Reconnect();
                break;
            case SocketEvent.Closed(var message, var needsUser):
                Phase = needsUser ? SessionPhase.Failed : SessionPhase.Connecting;
                RefreshMood();
                Publish(message, false);
                if (needsUser) Failed?.Invoke(message);
                else _ = Reconnect();
                break;
            case SocketEvent.TurnDone:
                said = "";
                heard = "";
                localHeard = "";
                saidFresh = true;
                heardFresh = true;
                CaptionCleared?.Invoke();
                if (Phase == SessionPhase.Live) Publish(MicMuted ? "Mic off" : "Listening", !MicMuted);
                break;
        }
    }

    async Task RunCalls(List<ModelCall> calls)
    {
        working = true;
        RefreshMood();
        Publish("Working", true);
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
        if (hangUp) HangUp();
        else Publish(MicMuted ? "Mic off" : "Listening", Phase == SessionPhase.Live && !MicMuted);
    }

    void OnLocalFinal(string text)
    {
        localHeard = text;
        lastLocalFinal = DateTime.UtcNow;
        Caption?.Invoke(text);
        Status?.Invoke(text, Phase == SessionPhase.Live);
        _ = Task.Run(async () =>
        {
            await Task.Delay(900);
            if (Phase != SessionPhase.Live || working) return;
            if (lastGeminiHeard >= lastLocalFinal.AddSeconds(-2)) return;
            if (string.IsNullOrWhiteSpace(text)) return;
            heard = text;
            await socket.SendText(text);
        });
    }

    void Transmit(SpeechWindow.Step step)
    {
        switch (step.Kind)
        {
            case SpeechWindow.Kind.Send:
                foreach (var chunk in step.Chunks ?? []) socket.SendAudio(chunk);
                break;
            case SpeechWindow.Kind.Close:
                _ = socket.EndAudio();
                break;
            case SpeechWindow.Kind.Ping:
                socket.SendAudio(new byte[3200]);
                _ = socket.EndAudio();
                break;
        }
    }

    void RefreshMood()
    {
        if (Phase != SessionPhase.Live) Mood = PointerMood.Offline;
        else if (working) Mood = PointerMood.Working;
        else if ((DateTime.UtcNow - lastSpeech).TotalSeconds < 0.6) Mood = PointerMood.Hearing;
        else Mood = PointerMood.Listening;
    }

    async Task SendFrame()
    {
        if (Phase != SessionPhase.Live || working || socket.InputHeld) return;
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
        if (Preferences.ApiKey != null && Phase != SessionPhase.Failed) await Start();
    }

    void RecoverMic()
    {
        if (!OnCall || MicMuted || !voice.Stalled) return;
        try { voice.StartMic(VoiceEngine.Mode.Call); } catch { }
    }

    void Fail(string message)
    {
        Stop(listen: true);
        Phase = SessionPhase.Failed;
        Publish(message, false);
        Failed?.Invoke(message);
        Caption?.Invoke(message);
        ListenForName();
    }

    void Publish(string text, bool live)
    {
        StatusText = text;
        Status?.Invoke(text, live);
    }

    public void Dispose()
    {
        Stop();
        wake.Dispose();
        speech.Dispose();
        voice.Dispose();
        outbound.Dispose();
        socket.Dispose();
        frameTimer.Dispose();
        micWatch.Dispose();
    }
}
