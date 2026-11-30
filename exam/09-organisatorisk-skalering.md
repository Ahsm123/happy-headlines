# Oversigt

| Underspørgsmål                                 | Kør / vis                                    | Slide   | Tid       |
|------------------------------------------------|----------------------------------------------|---------|-----------|
| 1. Udfordringer når teamet vokser              | Ingen demo                                   | 1 – 5   | 5 min     |
| 2. Risikoanalyse: Scrum → skaleret framework   | Skitse af HappyHeadlines, ingen live demo    | 6 – 10  | 5 min     |
| 3. Risikoanalyse som grundlag for go/no-go     | Ingen demo                                   | 11 – 14 | 5 min     |

15 min i alt. Slide 15 (kilder) og 16 (backup: FMEA-metoden) bruges kun i eksaminationen.

Filer til denne demo: `exam/09-organisatorisk-skalering.pptx`. Tallene på slide 6 og 9 kommer fra repoet og fra
`scripts/dora.ps1`.

# Tidsplan

## Del 1: teori (5 min)

| Slide | Indhold                                   | Tid  |
|-------|-------------------------------------------|------|
| 1 – 2 | Titel og overblik                         | 0:30 |
| 3     | Brooks n(n−1)/2 og Scrum Guide            | 1:15 |
| 4     | Seks udfordringer                         | 1:45 |
| 5     | AoS kap. 3: funktionel, matrix, agil      | 1:30 |

## Del 2: skitse og risikoanalyse (5 min)

| Slide | Indhold                                   | Tid  |
|-------|-------------------------------------------|------|
| 6     | HappyHeadlines i dag: fire tal fra repoet | 1:00 |
| 7     | Skitse: fem teams langs Y-aksen           | 1:00 |
| 8     | Frameworks: hvorfor LeSS                  | 0:45 |
| 9     | FMEA-tabellen, tre risici på 243          | 1:30 |
| 10    | Mitigering, RPN før og efter              | 0:45 |

Slide 8 er den, der kan skæres. Er du bagud, så sig kun: "SAFe er til 50–125 personer, vi er 30, derfor LeSS."

## Del 3: go/no-go og kritik (5 min)

| Slide | Indhold                                   | Tid  |
|-------|-------------------------------------------|------|
| 11    | Fem trin fra RPN til beslutning           | 1:00 |
| 12    | Go med betingelser, pilot                 | 1:30 |
| 13    | Hvor risikoanalysen svigter               | 1:45 |
| 14    | Konklusion                                | 0:45 |

# hvor kommer tallene fra

Køres ikke under fremlæggelsen. Alle kommandoer køres fra repo-roden i PowerShell.

7 / 7 services refererer begge delte biblioteker (slide 6):

````
Select-String -Path src/*/*.csproj -Pattern 'ProjectReference' | ForEach-Object { $_.Line -replace '.*\\(HappyHeadlines\.[A-Za-z]+)\.csproj.*','$1' } | Group-Object | Select-Object Count, Name
````

Forventet: `7 HappyHeadlines.Contracts` og `7 HappyHeadlines.ServiceDefaults`.

7 pipelines bygger ved én ændring i Contracts (slide 6):

````
(Select-String -Path .github/workflows/*.yml -Pattern 'HappyHeadlines.Contracts/').Count
````

Forventet: `7`. Det er `paths:`-filteret i hver workflow.

3 / 7 services har tests (slide 6):

````
Get-ChildItem tests -Directory | Select-Object -ExpandProperty Name
````

Forventet: ArticleApi, CommentApi og NewsletterApi.

2 / 7 services scrapes af Prometheus (slide 6 og R2):

````
Select-String -Path prometheus/prometheus.yml -Pattern 'job_name'
````

Forventet: kun `article-api` og `comment-api`.

ArticlePublishedEvent bruges på tværs af tre teams (R1):

````
Get-ChildItem src -Recurse -Filter *.cs | Where-Object FullName -notmatch '\\obj\\' | Select-String 'ArticlePublishedEvent' -List | ForEach-Object { $_.Path -replace '.*\\src\\([^\\]+)\\.*','$1' } | Sort-Object -Unique
````

Forventet: ArticleApi, NewsletterApi og PublisherApi (plus Contracts selv). I skitsen ligger de i Artikel, Abonnement og
Redaktion.

Baseline for R7 og exit criteria (4,9 images pr. uge, lead time 0,9 min, målt 27/11): se `exam/06-automation-devops.md`,
Demo 2.

# Hvis censor spørger: svar til de oplagte spørgsmål

- **Hvorfor 1 · 3 · 9?** Eget valg, så store risici skiller sig ud. AoS beskriver FMEA i kap. 16 (s. 264–267). Tjek
  bogens skala inden eksamen. Backup-slide 16 viser metoden.
- **Hvorfor D = 9 på R2?** Uden en ejer opdager man først det manglende overblik ved en hændelse. Spørgsmål 8 viste, at
  Prometheus allerede i dag ikke ser 5 af 7 services.
- **Hvorfor LeSS og ikke Nexus?** Begge passer i størrelse. LeSS fordi HappyHeadlines er ét produkt med ét backlog. Nexus
  ville være det mindste skridt fra Scrum, og det er et fair alternativ.
- **Hvorfor ikke SAFe?** Et ART er 50–125 personer. Med ca. 30 personer får man rollerne uden behovet.
- **Hvad med at lade være?** Status quo er trin 2 på slide 11: ét Scrum-team på 30 personer har 435
  kommunikationslinjer, og Scrum Guide siger typisk 10 eller færre.
- **Hvorfor pilot med Redaktion og Artikel?** Det er det tættest koblede par (ArticlePublishedEvent). Virker
  koordineringen dér, virker den for resten. Læserdialog har ingen afhængigheder og ville ikke teste noget.
- **Hvad er en barrier condition?** AoS kap. 18: betingelser, der skal være opfyldt, før en ændring går videre. Bogens
  indeks henviser fra "go/no-go processes" til barrier conditions.
