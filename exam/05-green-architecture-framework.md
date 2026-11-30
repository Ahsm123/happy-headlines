# Oversigt

| Underspørgsmål                     | Kør / vis                                         | Slide   |
|------------------------------------|---------------------------------------------------|---------|
| 1. Hovedprincipperne bag GAF       | Ingen demo                                        | 4 – 6   |
| 2. Taktikker med før og efter      | Demo 1: teaser, Demo 2: index, Demo 3: logging    | 8 – 11  |
| 3. GAF og skalerbarhed             | Vis tallene fra headroom-testen (Seq på ~74 %)    | 13, 14  |

Filer til denne demo: `compose.gaf.yaml`, `scripts/explain-publishdate.sql`. Før og efter for hver taktik står i
`docs/green-optimizations.md`.

# Kør compose

compose.gaf.yaml slår `Features:SubscriberService` til i NewsletterApi, så den sender nyhedsbreve og logger, når en
artikel publiceres.

````
docker compose -f compose.yaml -f compose.gaf.yaml up -d --build
````

# Seed artikler

````
@'
INSERT INTO "Articles" ("Id","Title","Content","Author","PublishDate","Region")
SELECT gen_random_uuid(), 'Title ' || i, repeat('x', 2000), 'seed', now() - i * interval '1 minute', 3
FROM generate_series(1, 1000) i;
'@ | docker compose exec -T europe-db psql -U postgres -d articledb
````

Lægger 1000 artikler på 2000 tegn i Europes database. `Region = 3` er Europe i enum'en.

# Demo 1: teaser i stedet for hele artiklen (slide 8)

**Taktik:** Avoid Unnecessary Resources

Vis før og efter i koden:

````
git show 5ba4cc4 -- src/HappyHeadlines.ArticleApi/Services/ArticleService.cs
````

Slet den cachede liste, så kaldet går til databaserne:

````
docker compose exec redis redis-cli -a kalo DEL ArticleApilatest
````

Hent de 50 nyeste og vis teaserens længde:

````
Invoke-RestMethod "http://localhost:8080/api/v1/latest/articles?count=50" | Select-Object -First 3 Title, @{ n = 'TeaserLength'; e = { $_.teaser.Length } }
````

Forventet: `TeaserLength` er 200, selvom artiklerne er på 2000 tegn.

Vis størrelsen på hele svaret:

````
(Invoke-WebRequest -UseBasicParsing "http://localhost:8080/api/v1/latest/articles?count=50").RawContentLength
````

Forventet: omkring 15-20 KB for 50 artikler. Med hele artikler ville det være over 100 KB.

Vis, at testene holder det fast:

````
dotnet test tests/HappyHeadlines.ArticleApi.Tests --filter "FullyQualifiedName~Latest"
````

Forventet: 4 tests består, blandt andet `Latest_LongContent_ReturnsTeaserOf200Chars` og `Latest_CountAboveMax_IsClamped`.

# Demo 2: index på PublishDate (slide 9)

**Taktik:** Use Efficient Technology (databaser)

Vis ændringen i koden:

````
git show 8da4a97 -- src/HappyHeadlines.ArticleApi/Data
````

Kør målingen:

````
Get-Content scripts/explain-publishdate.sql | docker compose exec -T europe-db psql -U postgres -d articledb
````

Seeder 100.000 artikler, kører `EXPLAIN (ANALYZE, BUFFERS)` på latest-queryen uden og med index, og sletter seed-data
igen.

Se på:

- Planen: `Parallel Seq Scan` + `Sort` uden index, `Index Scan Backward` med index
- `Buffers: shared hit=...`: pages read
- `Execution Time`

Tallene fra `docs/green-optimizations.md`:

|        | Plan                     | Pages read | Time     |
|--------|--------------------------|------------|----------|
| Før    | Parallel Seq Scan + Sort | 1.466      | 63,1 ms  |
| Efter  | Index Scan Backward      | 3          | 0,197 ms |

# Demo 3: én log pr. nyhedsbrev (slide 10)

**Taktik:** Reduce Logging (Accept Lower Fidelity)

Vis før og efter i koden:

````
git show a804705 -- src/HappyHeadlines.NewsletterApi
````

Publicér en artikel:

````
Invoke-RestMethod -Method Post "http://localhost:8084/api/v1/publications" -ContentType "application/json" -Body '{"title":"GAF demo","content":"Grøn arkitektur","author":"demo","region":"Europe"}'
````

Åbn Seq på http://localhost:5342 og søg efter `SubCount is not null`.

Forventet: én linje, `Article: GAF demo was sent to 1 subscribers in Europe`, uden e-mailadresser.

`SubscriberClient` er en fake med 4 hardcodede abonnenter, så forskellen i mængden ses ikke live. Den ses i koden: før
var det én linje pr. abonnent, så 10.000 abonnenter ville give 10.000 linjer pr. artikel.

# Cleanup

````
@'
DELETE FROM "Articles" WHERE "Author" IN ('seed', 'demo');
'@ | docker compose exec -T europe-db psql -U postgres -d articledb
````

Gå tilbage til den normale compose, hvor SubscriberService er slået fra:

````
docker compose -f compose.yaml up -d newsletter-api
````
