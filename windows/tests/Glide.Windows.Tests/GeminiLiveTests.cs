using System.Text.Json;
using Glide.Windows;
using Xunit;

namespace Glide.Windows.Tests;

public class GeminiLiveTests
{
    [Fact]
    public void ScreenshotTravelsInsideTheToolResponse()
    {
        var reply = new ModelReply
        {
            Id = "1",
            Name = "click",
            Body = new Dictionary<string, object?> { ["result"] = "done" },
            Screenshot = [1, 2, 3],
        };
        var json = GeminiLive.ReplyJson(reply);
        var parts = Assert.IsType<object[]>(json["parts"]);
        var inline = Assert.IsType<Dictionary<string, object?>>(Assert.IsType<Dictionary<string, object?>>(parts[0])["inlineData"]);
        Assert.Equal("image/jpeg", inline["mimeType"]);
        Assert.Equal("AQID", inline["data"]);
        Assert.False(GeminiLive.ReplyJson(new ModelReply { Id = "1", Name = "click", Body = [] }).ContainsKey("parts"));
    }

    [Fact]
    public void SetupAsksForSpeechAndTranscription()
    {
        var setup = Assert.IsType<Dictionary<string, object?>>(GeminiLive.Setup(true, ActionRunner.Declarations(), null));
        var body = Assert.IsType<Dictionary<string, object?>>(setup["setup"]);
        Assert.Equal("models/gemini-4-live", body["model"]);
        var generation = Assert.IsType<Dictionary<string, object?>>(body["generationConfig"]);
        Assert.Equal(["AUDIO"], Assert.IsType<string[]>(generation["responseModalities"]));
        Assert.True(body.ContainsKey("inputAudioTranscription"));
        Assert.True(body.ContainsKey("outputAudioTranscription"));
        var text = JsonSerializer.Serialize(setup);
        Assert.Contains("START_SENSITIVITY_HIGH", text);
        Assert.Contains("inputAudioTranscription", text);
        Assert.Contains("END_SENSITIVITY_LOW", text);
    }

    [Fact]
    public void ClassifiesFailures()
    {
        Assert.Equal(SocketFailureKind.Billing, GeminiLive.Classify("Your prepayment credits are depleted. Please go to AI Studio at"));
        Assert.Equal(SocketFailureKind.InvalidKey, GeminiLive.Classify("API key not valid. Please pass a valid API key."));
        Assert.Equal(SocketFailureKind.Billing, GeminiLive.Classify("You exceeded your current quota"));
        Assert.Equal(SocketFailureKind.Unknown, GeminiLive.Classify(""));
    }
}
