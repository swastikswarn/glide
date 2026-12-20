using Glide.Windows;
using Xunit;

namespace Glide.Windows.Tests;

public class WakePhraseTests
{
    [Theory]
    [InlineData("Hey Glide")]
    [InlineData("hey glide YouTube kholo")]
    [InlineData("Glide open Chrome")]
    [InlineData("so anyway hey Glide what is this")]
    [InlineData("Arre Glide suno")]
    [InlineData("Hey Glyde")]
    public void WakesOnlyWhenCalled(string call) => Assert.NotNull(WakePhrase.WordsAfterName(call));

    [Theory]
    [InlineData("Hey you know what let us order food")]
    [InlineData("Are June mein chalte hain")]
    [InlineData("I read about Glide")]
    [InlineData("play some music")]
    [InlineData("hey")]
    [InlineData("")]
    [InlineData("Juneau is in Alaska")]
    [InlineData("Hi John")]
    [InlineData("Do you know")]
    [InlineData("Hey Juna")]
    [InlineData("Hey Junaid kal milte hain")]
    public void IgnoresSpeechThatIsNotACall(string other) => Assert.Null(WakePhrase.WordsAfterName(other));

    [Theory]
    [InlineData("Hey Glide")]
    [InlineData("hey glide hey glide")]
    [InlineData("Glide")]
    public void TellsABareCallFromARequest(string only) => Assert.Empty(WakePhrase.WordsAfterName(only)!);

    [Fact]
    public void KeepsTheWordsAfterTheName() =>
        Assert.Equal(["youtube", "kholo"], WakePhrase.WordsAfterName("Hey Glide YouTube kholo")!);
}
