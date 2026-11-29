namespace HappyHeadlines.ProfanityApi.Filtering;

public sealed class ProfanityFilter : IProfanityFilter
{
    public string Filter(string text, IReadOnlyCollection<string> words)
    {
        // Pre-condition brudt: kast exception
        ArgumentNullException.ThrowIfNull(text);
        ArgumentNullException.ThrowIfNull(words);
        if (words.Any(w => string.IsNullOrEmpty(w) || !w.All(char.IsLetter)))
            throw new ArgumentException("Every word must be non-empty and contain only letters", nameof(words));

        var banned = new HashSet<string>(words, StringComparer.OrdinalIgnoreCase);
        var result = text.ToCharArray();

        // ∀k i post-condition: én gennemgang af text, token for token
        var i = 0;
        while (i < text.Length)
        {
            if (!char.IsLetter(text[i]))
            {
                i++;
                continue;
            }

            var j = i;
            while (j < text.Length && char.IsLetter(text[j]))
                j++;

            if (banned.Contains(text[i..j]))
                Array.Fill(result, '*', i, j - i);

            i = j;
        }

        return new string(result);
    }
}
