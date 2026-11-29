namespace HappyHeadlines.ProfanityApi.Filtering;

public interface IProfanityFilter
{
    // Uformel specifikation:
    //   Returnerer text, hvor ordene i words er fjernet.
    //
    // Formel specifikation:
    //   letter(c)    = char.IsLetter(c)
    //   token(i, j)  = 0 ≤ i < j ≤ text.Length
    //                  and ∀k: i ≤ k < j ⇒ letter(text[k])
    //                  and (i = 0 or not letter(text[i-1]))
    //                  and (j = text.Length or not letter(text[j]))
    //   banned(i, j) = ∃w ∈ words: text[i..j) = w, uden hensyn til store/små bogstaver
    //   masked(k)    = ∃i, j: token(i, j) and banned(i, j) and i ≤ k < j
    //
    //   Pre:  text ≠ null and words ≠ null
    //         and ∀w ∈ words: w ≠ null and w ≠ "" and ∀c ∈ w: letter(c)
    //   Post: result.Length = text.Length
    //         and ∀k: 0 ≤ k < text.Length ⇒
    //               (masked(k) ⇒ result[k] = '*')
    //           and (not masked(k) ⇒ result[k] = text[k])
    string Filter(string text, IReadOnlyCollection<string> words);
}
