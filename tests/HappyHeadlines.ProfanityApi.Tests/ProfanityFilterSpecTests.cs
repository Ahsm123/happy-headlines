using HappyHeadlines.ProfanityApi.Filtering;

namespace HappyHeadlines.ProfanityApi.Tests;

// Én test pr. del af den formelle specifikation i IProfanityFilter.
// Det er acceptkriterierne for en leverandør.
public class ProfanityFilterSpecTests
{
    private readonly IProfanityFilter _filter = new ProfanityFilter();
    private readonly string[] _words = ["fjols"];

    // Pre: text ≠ null
    [Fact]
    public void Pre_NullText_Throws() =>
        Assert.Throws<ArgumentNullException>(() => _filter.Filter(null!, _words));

    // Pre: ∀w ∈ words: w ≠ "" and ∀c ∈ w: letter(c)
    [Theory]
    [InlineData("")]
    [InlineData("dumme fjols")]
    [InlineData("f*ck")]
    public void Pre_InvalidWord_Throws(string word) =>
        Assert.Throws<ArgumentException>(() => _filter.Filter("tekst", [word]));

    // Post: result.Length = text.Length
    [Fact]
    public void Post_LengthIsPreserved() =>
        Assert.Equal("Du er et fjols!".Length, _filter.Filter("Du er et fjols!", _words).Length);

    // Post: masked(k) ⇒ result[k] = '*'
    [Fact]
    public void Post_BannedTokenIsMasked() =>
        Assert.Equal("Du er et *****!", _filter.Filter("Du er et fjols!", _words));

    // banned: uden hensyn til store/små bogstaver
    [Fact]
    public void Post_MatchIgnoresCase() =>
        Assert.Equal("*****", _filter.Filter("FJOLS", _words));

    // token: kun hele ord, ikke dele af ord
    [Fact]
    public void Post_PartOfLongerWordIsNotMasked() =>
        Assert.Equal("fjolserier", _filter.Filter("fjolserier", _words));

    // Post: not masked(k) ⇒ result[k] = text[k]
    [Fact]
    public void Post_EverythingElseIsUntouched() =>
        Assert.Equal("Hej, verden!", _filter.Filter("Hej, verden!", _words));
}
