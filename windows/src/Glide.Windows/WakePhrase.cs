using System.Globalization;
using System.Speech.AudioFormat;
using System.Speech.Recognition;

namespace Glide.Windows;

sealed class WakePhrase : IDisposable
{
    public const string Name = "Glide";

    public event Action<List<byte[]>>? Woke;
    public SpeechWindow Window { get; private set; } = new();
    public bool HeardMore { get; private set; }
    public bool Usable => engine != null;
    public static bool Denied { get; private set; }

    readonly List<byte[]> recent = [];
    double recentSeconds;
    SpeechRecognitionEngine? engine;
    PcmPipe? pipe;
    bool awake;
    bool running;

    public static string[]? WordsAfterName(string text)
    {
        var greetings = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
        {
            "hey", "hi", "hello", "ok", "okay", "he", "hay", "oh", "are", "arre", "arey", "play",
        };
        var soundsLike = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { Name, "glyde", "glideh" };
        var words = SplitWords(text);
        var call = -1;
        for (var i = 0; i < words.Count; i++)
        {
            if (i == 0 ? words[i] == Name.ToLowerInvariant() : soundsLike.Contains(words[i]) && greetings.Contains(words[i - 1]))
            {
                call = i;
                break;
            }
        }
        if (call < 0) return null;
        return words.Skip(call + 1).Where(word => !soundsLike.Contains(word) && !greetings.Contains(word)).ToArray();
    }

    static List<string> SplitWords(string text)
    {
        var words = new List<string>();
        var current = new System.Text.StringBuilder();
        foreach (var ch in text.ToLowerInvariant())
        {
            if (char.IsLetter(ch)) current.Append(ch);
            else if (current.Length > 0)
            {
                words.Add(current.ToString());
                current.Clear();
            }
        }
        if (current.Length > 0) words.Add(current.ToString());
        return words;
    }

    public void Start()
    {
        if (running) return;
        StopEngine();
        try
        {
            engine = CreateEngine();
            if (engine == null) return;
            pipe = new PcmPipe();
            engine.SetInputToAudioStream(pipe, new SpeechAudioFormatInfo(16000, AudioBitsPerSample.Sixteen, AudioChannel.Mono));
            engine.SpeechHypothesized += OnHeard;
            engine.SpeechRecognized += OnHeard;
            engine.RecognizeCompleted += (_, _) =>
            {
                if (running && engine != null)
                {
                    try { engine.RecognizeAsync(RecognizeMode.Multiple); } catch { }
                }
            };
            engine.RecognizeAsync(RecognizeMode.Multiple);
            running = true;
            Denied = false;
        }
        catch (Exception)
        {
            Denied = true;
            StopEngine();
        }
    }

    public void Hear(byte[] chunk, bool sound)
    {
        recent.Add(chunk);
        recentSeconds += chunk.Length / 32000.0;
        while (recentSeconds > 3.2 && recent.Count > 1)
        {
            recentSeconds -= recent[0].Length / 32000.0;
            recent.RemoveAt(0);
        }
        switch (Window.Take(chunk, sound))
        {
            case { Kind: SpeechWindow.Kind.Send }:
            case { Kind: SpeechWindow.Kind.Close }:
                pipe?.Add(chunk);
                break;
            default:
                pipe?.Add(chunk);
                break;
        }
    }

    public void Reset()
    {
        Window = new SpeechWindow();
        recent.Clear();
        recentSeconds = 0;
        awake = false;
        HeardMore = false;
    }

    public void Dispose()
    {
        running = false;
        StopEngine();
    }

    void OnHeard(object? sender, SpeechRecognizedEventArgs args) => Consider(args.Result?.Text);
    void OnHeard(object? sender, SpeechHypothesizedEventArgs args) => Consider(args.Result?.Text);

    void Consider(string? text)
    {
        if (string.IsNullOrWhiteSpace(text) || awake) return;
        var rest = WordsAfterName(text);
        if (rest == null) return;
        HeardMore = rest.Length > 0;
        awake = true;
        Woke?.Invoke(recent.ToList());
    }

    static SpeechRecognitionEngine? CreateEngine()
    {
        var cultures = new[]
        {
            CultureInfo.CurrentUICulture,
            new CultureInfo("en-IN"),
            new CultureInfo("en-US"),
            new CultureInfo("en-GB"),
        };
        foreach (var culture in cultures.DistinctBy(item => item.Name))
        {
            try
            {
                var engine = new SpeechRecognitionEngine(culture);
                engine.LoadGrammar(new DictationGrammar());
                var builder = new GrammarBuilder { Culture = culture };
                builder.Append(new Choices("Hey Glide", "Hi Glide", "Hello Glide", "Glide", "Hey Glyde", "OK Glide"));
                engine.LoadGrammar(new Grammar(builder) { Name = "wake" });
                return engine;
            }
            catch
            {
                // Try the next installed recognizer.
            }
        }
        try
        {
            var engine = new SpeechRecognitionEngine();
            engine.LoadGrammar(new DictationGrammar());
            return engine;
        }
        catch
        {
            return null;
        }
    }

    void StopEngine()
    {
        running = false;
        try { engine?.RecognizeAsyncCancel(); } catch { }
        try { engine?.Dispose(); } catch { }
        engine = null;
        pipe?.Complete();
        pipe = null;
    }

    sealed class PcmPipe : Stream
    {
        readonly AutoResetEvent ready = new(false);
        readonly Queue<byte[]> queue = new();
        byte[] current = [];
        int offset;
        bool done;

        public void Add(byte[] chunk)
        {
            lock (queue) queue.Enqueue(chunk);
            ready.Set();
        }

        public void Complete()
        {
            done = true;
            ready.Set();
        }

        public override int Read(byte[] buffer, int start, int count)
        {
            while (true)
            {
                if (offset < current.Length)
                {
                    var n = Math.Min(count, current.Length - offset);
                    Buffer.BlockCopy(current, offset, buffer, start, n);
                    offset += n;
                    return n;
                }
                lock (queue)
                {
                    if (queue.Count > 0)
                    {
                        current = queue.Dequeue();
                        offset = 0;
                        continue;
                    }
                }
                if (done) return 0;
                ready.WaitOne(40);
            }
        }

        public override bool CanRead => true;
        public override bool CanSeek => false;
        public override bool CanWrite => false;
        public override long Length => throw new NotSupportedException();
        public override long Position { get => throw new NotSupportedException(); set => throw new NotSupportedException(); }
        public override void Flush() { }
        public override long Seek(long offset, SeekOrigin origin) => throw new NotSupportedException();
        public override void SetLength(long value) => throw new NotSupportedException();
        public override void Write(byte[] buffer, int offset, int count) => throw new NotSupportedException();
    }
}
