using System.Net.WebSockets;
using System.Text;
using System.Text.Json;

namespace Glide.Windows;

sealed class ModelCall
{
    public required string Id { get; init; }
    public required string Name { get; init; }
    public Dictionary<string, JsonElement> Args { get; init; } = [];
}

sealed class ModelReply
{
    public required string Id { get; init; }
    public required string Name { get; init; }
    public required Dictionary<string, object?> Body { get; init; }
    public byte[]? Screenshot { get; init; }
}

abstract record SocketEvent
{
    public sealed record Ready : SocketEvent;
    public sealed record Audio(byte[] Pcm) : SocketEvent;
    public sealed record Spoken(string Text) : SocketEvent;
    public sealed record Heard(string Text) : SocketEvent;
    public sealed record Interrupted : SocketEvent;
    public sealed record TurnDone : SocketEvent;
    public sealed record Calls(List<ModelCall> Items) : SocketEvent;
    public sealed record CallsCancelled(List<string> Ids) : SocketEvent;
    public sealed record Resume(string Handle) : SocketEvent;
    public sealed record GoAway : SocketEvent;
    public sealed record Closed(string Message, bool NeedsUser) : SocketEvent;
}

sealed class GeminiLive : IDisposable
{
    public const string Model = "gemini-4-live";
    const string Endpoint = "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent";

    readonly HttpClient http = new() { Timeout = TimeSpan.FromSeconds(10) };
    ClientWebSocket? socket;
    CancellationTokenSource? listenCancel;
    public bool Ready { get; private set; }
    public bool InputHeld { get; set; }
    public event Action<SocketEvent>? Event;

    public static async Task<string?> CheckKey(string key)
    {
        using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(10) };
        using var request = new HttpRequestMessage(HttpMethod.Get, $"https://generativelanguage.googleapis.com/v1beta/models/{Model}");
        request.Headers.Add("x-goog-api-key", key);
        try
        {
            using var response = await http.SendAsync(request);
            var body = await response.Content.ReadAsStringAsync();
            if (response.IsSuccessStatusCode) return null;
            try
            {
                using var doc = JsonDocument.Parse(body);
                return doc.RootElement.GetProperty("error").GetProperty("message").GetString() ?? $"Gemini answered with HTTP {(int)response.StatusCode}.";
            }
            catch
            {
                return $"Gemini answered with HTTP {(int)response.StatusCode}.";
            }
        }
        catch (Exception error)
        {
            return "Couldn't reach Gemini: " + error.Message;
        }
    }

    public async Task Connect(string apiKey, bool speaks, object tools, string? resume)
    {
        DisposeSocket();
        socket = new ClientWebSocket();
        listenCancel = new CancellationTokenSource();
        var uri = new Uri($"{Endpoint}?key={Uri.EscapeDataString(apiKey)}");
        await socket.ConnectAsync(uri, listenCancel.Token);
        _ = Listen(listenCancel.Token);
        await Send(Setup(speaks, tools, resume));
        _ = Task.Run(async () =>
        {
            await Task.Delay(15000);
            if (!Ready) Event?.Invoke(new SocketEvent.Closed("Gemini took too long to connect.", false));
        });
    }

    static object Setup(bool speaks, object tools, string? resume)
    {
        var generation = new Dictionary<string, object?>
        {
            ["responseModalities"] = new[] { speaks ? "AUDIO" : "TEXT" },
            ["mediaResolution"] = "MEDIA_RESOLUTION_HIGH",
        };
        if (speaks)
        {
            generation["speechConfig"] = new { voiceConfig = new { prebuiltVoiceConfig = new { voiceName = "Charon" } } };
        }
        var setup = new Dictionary<string, object?>
        {
            ["model"] = "models/" + Model,
            ["generationConfig"] = generation,
            ["systemInstruction"] = new { parts = new[] { new { text = SessionPrompt.Text } } },
            ["tools"] = tools,
            ["realtimeInputConfig"] = new
            {
                automaticActivityDetection = new
                {
                    disabled = false,
                    startOfSpeechSensitivity = "START_SENSITIVITY_LOW",
                    endOfSpeechSensitivity = "END_SENSITIVITY_HIGH",
                    silenceDurationMs = 500,
                },
            },
            ["inputAudioTranscription"] = new { },
            ["sessionResumption"] = resume == null ? new { } : new { handle = resume },
            ["contextWindowCompression"] = new { triggerTokens = "25000", slidingWindow = new { targetTokens = "12000" } },
        };
        if (speaks) setup["outputAudioTranscription"] = new { };
        return new { setup };
    }

    public Task SendAudio(byte[] pcm) => SendLive(new { audio = new { mimeType = "audio/pcm;rate=16000", data = Convert.ToBase64String(pcm) } });
    public Task EndAudio() => SendLive(new { audioStreamEnd = true });
    public Task SendFrame(byte[] jpeg) => SendLive(new { video = new { mimeType = "image/jpeg", data = Convert.ToBase64String(jpeg) } });
    public Task SendText(string text) => SendLive(new { text });

    public Task SendReplies(IEnumerable<ModelReply> replies)
    {
        if (!Ready) return Task.CompletedTask;
        var responses = replies.Select(reply =>
        {
            var json = new Dictionary<string, object?>
            {
                ["id"] = reply.Id,
                ["name"] = reply.Name,
                ["response"] = reply.Body,
            };
            if (reply.Screenshot != null)
            {
                json["parts"] = new[] { new { inlineData = new { mimeType = "image/jpeg", data = Convert.ToBase64String(reply.Screenshot) } } };
            }
            return json;
        });
        return Send(new { toolResponse = new { functionResponses = responses } });
    }

    Task SendLive(object input) => Ready && !InputHeld ? Send(new { realtimeInput = input }) : Task.CompletedTask;

    async Task Send(object message)
    {
        if (socket?.State != WebSocketState.Open) return;
        var json = JsonSerializer.Serialize(message);
        var bytes = Encoding.UTF8.GetBytes(json);
        await socket.SendAsync(bytes, WebSocketMessageType.Text, true, CancellationToken.None);
    }

    async Task Listen(CancellationToken cancel)
    {
        var buffer = new byte[1024 * 256];
        var message = new MemoryStream();
        try
        {
            while (socket?.State == WebSocketState.Open && !cancel.IsCancellationRequested)
            {
                var result = await socket.ReceiveAsync(buffer, cancel);
                if (result.MessageType == WebSocketMessageType.Close)
                {
                    Event?.Invoke(new SocketEvent.Closed(socket.CloseStatusDescription ?? "Gemini closed the session.", false));
                    return;
                }
                message.Write(buffer, 0, result.Count);
                if (!result.EndOfMessage) continue;
                Ingest(message.ToArray());
                message.SetLength(0);
            }
        }
        catch (OperationCanceledException) { }
        catch (Exception error)
        {
            Event?.Invoke(new SocketEvent.Closed("Can't reach Gemini: " + error.Message, false));
        }
    }

    void Ingest(byte[] data)
    {
        using var doc = JsonDocument.Parse(data);
        var root = doc.RootElement;
        if (root.TryGetProperty("setupComplete", out _))
        {
            Ready = true;
            Event?.Invoke(new SocketEvent.Ready());
        }
        if (root.TryGetProperty("serverContent", out var content))
        {
            if (content.TryGetProperty("interrupted", out var interrupted) && interrupted.GetBoolean())
                Event?.Invoke(new SocketEvent.Interrupted());
            if (content.TryGetProperty("inputTranscription", out var heard) && heard.TryGetProperty("text", out var heardText))
                Event?.Invoke(new SocketEvent.Heard(heardText.GetString() ?? ""));
            if (content.TryGetProperty("modelTurn", out var turn) && turn.TryGetProperty("parts", out var parts))
            {
                foreach (var part in parts.EnumerateArray())
                {
                    if (part.TryGetProperty("inlineData", out var inline) && inline.TryGetProperty("data", out var audio))
                        Event?.Invoke(new SocketEvent.Audio(Convert.FromBase64String(audio.GetString() ?? "")));
                    if (part.TryGetProperty("text", out var text) && !(part.TryGetProperty("thought", out var thought) && thought.GetBoolean()))
                        Event?.Invoke(new SocketEvent.Spoken(text.GetString() ?? ""));
                }
            }
            if (content.TryGetProperty("outputTranscription", out var spoken) && spoken.TryGetProperty("text", out var spokenText))
                Event?.Invoke(new SocketEvent.Spoken(spokenText.GetString() ?? ""));
            if (content.TryGetProperty("turnComplete", out var done) && done.GetBoolean())
                Event?.Invoke(new SocketEvent.TurnDone());
        }
        if (root.TryGetProperty("toolCall", out var toolCall) && toolCall.TryGetProperty("functionCalls", out var calls))
        {
            var items = new List<ModelCall>();
            foreach (var call in calls.EnumerateArray())
            {
                var args = new Dictionary<string, JsonElement>();
                if (call.TryGetProperty("args", out var rawArgs))
                {
                    foreach (var property in rawArgs.EnumerateObject()) args[property.Name] = property.Value.Clone();
                }
                items.Add(new ModelCall
                {
                    Id = call.GetProperty("id").GetString() ?? "",
                    Name = call.GetProperty("name").GetString() ?? "",
                    Args = args,
                });
            }
            InputHeld = true;
            Event?.Invoke(new SocketEvent.Calls(items));
        }
        if (root.TryGetProperty("toolCallCancellation", out var cancelled) && cancelled.TryGetProperty("ids", out var ids))
        {
            Event?.Invoke(new SocketEvent.CallsCancelled(ids.EnumerateArray().Select(id => id.GetString() ?? "").ToList()));
        }
        if (root.TryGetProperty("sessionResumptionUpdate", out var update)
            && update.TryGetProperty("resumable", out var resumable) && resumable.GetBoolean()
            && update.TryGetProperty("newHandle", out var handle))
        {
            Event?.Invoke(new SocketEvent.Resume(handle.GetString() ?? ""));
        }
        if (root.TryGetProperty("goAway", out _)) Event?.Invoke(new SocketEvent.GoAway());
    }

    void DisposeSocket()
    {
        Ready = false;
        listenCancel?.Cancel();
        try { socket?.Dispose(); } catch { }
        socket = null;
    }

    public void Dispose()
    {
        DisposeSocket();
        http.Dispose();
    }
}
