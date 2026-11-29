# Idéen

ProfanityApi var en stub: `Filter` returnerede bare teksten. Det er en lille, afgrænset funktion uden afhængigheder, og derfor en oplagt kandidat til at outsource. Demoen viser kontrakten, vi ville sende til en leverandør, og hvordan den bliver til acceptkriterier.

- Kontrakten: `src/HappyHeadlines.ProfanityApi/Filtering/IProfanityFilter.cs`
- Leverancen: `src/HappyHeadlines.ProfanityApi/Filtering/ProfanityFilter.cs`
- Acceptkriterierne: `tests/HappyHeadlines.ProfanityApi.Tests/ProfanityFilterSpecTests.cs`

```mermaid
flowchart LR
    subgraph Os["Vores kode (klient)"]
        CA[CommentApi] -->|POST /filter| PC[ProfanitiesController]
        DB[(profanity-db<br/>Words)] --> PC
    end
    PC -->|"lover Pre:<br/>text ≠ null, gyldige ord"| K{{"IProfanityFilter<br/>Pre + Post"}}
    K -->|"lover Post:<br/>samme længde, hele ord → *"| PF
    subgraph Lev["Leverandørens kode (server)"]
        PF[ProfanityFilter]
    end
    T[ProfanityFilterSpecTests<br/>9 accepttests] -. tjekker .-> PF
    K -. udledt af .-> T
```

Klienten står inde for pre-conditionen, og leverandøren står inde for post-conditionen. Testene er udledt af kontrakten, og de afgør, om leverancen bliver godkendt.

# 1. Den uformelle specifikation

Vis første kommentar i `IProfanityFilter.cs`:

````
Returnerer text, hvor ordene i words er fjernet.
````

Den overholder Eriksens tre regler: begge parametre er nævnt, den siger hvad der returneres, og typen passer. Alligevel kan leverandøren ikke svare på:

- Fjernet eller maskeret? Skal længden ændres?
- Store og små bogstaver: er `FJOLS` det samme som `fjols`?
- Hele ord eller dele af ord? Bliver `fjolserier` ramt? (Scunthorpe-problemet)
- Hvad er et ord: hvad med `fjols!` og `fjols,`?
- Hvad hvis `text` er null, eller et forbudt ord er tomt eller indeholder mellemrum?

# 2. Den formelle specifikation

Vis resten af kommentaren. Hvert spørgsmål har nu et svar:

| Spørgsmål | Hvor i specifikationen |
|---|---|
| Fjernet eller maskeret | `result.Length = text.Length` og `result[k] = '*'` |
| Store/små bogstaver | `banned`: uden hensyn til store/små bogstaver |
| Hele ord | `token`: tegnet før og efter må ikke være et bogstav |
| Tegnsætning | `letter(c)`: `!` og `,` er ikke bogstaver, så de afslutter et token |
| Ugyldigt input | `Pre`: klientens ansvar. Brydes den, skylder leverandøren intet |
| Resten af teksten | `not masked(k) ⇒ result[k] = text[k]` |

Pre er det, klienten (CommentApi og vores controller) lover. Post er det, leverandøren lover.

# 3. Fra specifikation til tests

Vis `ProfanityFilterSpecTests.cs`. Hver test har en kommentar, der peger på den del af specifikationen, den tester. Testene er acceptkriterierne: leveringen er godkendt, når de er grønne.

````
dotnet test tests/HappyHeadlines.ProfanityApi.Tests
````

Forventet: 9 grønne tests.

# 4. En leverandør, der kun fik den uformelle version

Erstat indholdet af `Filter` i `ProfanityFilter.cs` med en implementering, der opfylder den uformelle specifikation til punkt og prikke:

````csharp
foreach (var w in words)
    text = text.Replace(w, "");
return text;
````

Kør testene igen. Forventet: 7 af 9 røde, bl.a.

- `Post_LengthIsPreserved`: ordet er fjernet, ikke maskeret
- `Post_PartOfLongerWordIsNotMasked`: `fjolserier` bliver til `erier`
- `Post_MatchIgnoresCase`: `FJOLS` slipper igennem
- `Pre_InvalidWord_Throws`: `dumme fjols` og `f*ck` bliver ikke afvist

Pointen: leverandøren har ikke gjort noget forkert i forhold til den uformelle aftale. Uenigheden opstår først ved aflevering, og så er det et spørgsmål om, hvem der skal betale.

Rul tilbage bagefter:

````
git checkout src/HappyHeadlines.ProfanityApi/Filtering/ProfanityFilter.cs
````

# 5. (Valgfrit) Hele vejen gennem systemet

````
docker compose -p happy-headlines up -d --build profanity-api comment-api
docker compose exec -T profanity-db psql -U postgres -d profanitydb -c "INSERT INTO \"Words\" (\"WordText\") VALUES ('fjols');"
````

````
Invoke-RestMethod -Method Post -Uri http://localhost:8081/api/v1/comments -ContentType 'application/json' -Body '{"articleId":"00000000-0000-0000-0000-000000000001","commentText":"Du er et fjols!"}'
````

Forventet: `commentText` er `Du er et *****!` og `isFiltered` er `true`.

# Kritiske pointer til del 3

- Pre-conditionen flytter ansvar til klienten. Vores controller læser ordene fra databasen uden at tjekke dem, så et ord med mellemrum i `Words` giver en exception og 500. Kontrakten gør det tydeligt, at det er vores fejl, ikke leverandørens.
- Specifikationen siger intet om performance eller hvilke tegn, der er "bogstaver" i andre alfabeter end `char.IsLetter`. Ikke-funktionelle krav skal i en anden del af kontrakten.
- Den er længere end koden. For en funktion på 20 linjer kunne man diskutere, om det er det værd. Til outsourcing er det: det er billigere at være præcis før end at være uenige efter.
