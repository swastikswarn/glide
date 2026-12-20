using System.Globalization;
using System.Speech.AudioFormat;
using System.Speech.Recognition;

namespace Glide.Windows;

sealed class CallSpeech : IDisposable
{
    public event Action<string>? Partial;
    public event Action<string>? Final;

    SpeechRecognitionEngine? engine;
    PcmPipe? pipe;
    bool running;

    public bool Usable => engine != null;

    public void Start()
    {
        if (running) return;
        Stop();
        try
        {
            engine = CreateEngine();
            if (engine == null) return;
            pipe = new PcmPipe();
            engine.SetInputToAudioStream(pipe, new SpeechAudioFormatInfo(16000, AudioBitsPerSample.Sixteen, AudioChannel.Mono));
            engine.SpeechHypothesized += (_, args) =>
            {
                var text = args.Result?.Text?.Trim();
                if (!string.IsNullOrWhiteSpace(text)) Partial?.Invoke(text);
            };
            engine.SpeechRecognized += (_, args) =>
            {
                var text = args.Result?.Text?.Trim();
                if (!string.IsNullOrWhiteSpace(text) && args.Result?.Confidence >= 0.35f) Final?.Invoke(text);
            };
            engine.RecognizeCompleted += (_, _) =>
            {
                if (running && engine != null)
                {
                    try { engine.RecognizeAsync(RecognizeMode.Multiple); } catch { }
                }
            };
            engine.RecognizeAsync(RecognizeMode.Multiple);
            running = true;
        }
        catch
        {
            Stop();
        }
    }

    public void Hear(byte[] pcm) => pipe?.Add(pcm);

    public void Dispose() => Stop();

    public void Stop()
    {
        running = false;
        try { engine?.RecognizeAsyncCancel(); } catch { }
        try { engine?.Dispose(); } catch { }
        engine = null;
        pipe?.Complete();
        pipe = null;
    }

    static SpeechRecognitionEngine? CreateEngine()
    {
        foreach (var culture in new[] { CultureInfo.CurrentUICulture, new CultureInfo("en-IN"), new CultureInfo("en-US"), new CultureInfo("en-GB") }.DistinctBy(item => item.Name))
        {
            try
            {
                var engine = new SpeechRecognitionEngine(culture);
                engine.LoadGrammar(new DictationGrammar());
                engine.EndSilenceTimeout = TimeSpan.FromMilliseconds(700);
                engine.EndSilenceTimeoutAmbiguous = TimeSpan.FromMilliseconds(900);
                return engine;
            }
            catch { }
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
