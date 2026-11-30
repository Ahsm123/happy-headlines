# Oversigt

| Underspørgsmål                              | Kør / vis                                             | Slide   |
|---------------------------------------------|-------------------------------------------------------|---------|
| 1. Automation over people i Venn-diagrammet | Ingen demo                                            | 4 – 6   |
| 2. Pipeline uden manuelle steps             | Demo 1: pipelinen, Demo 2: DORA-tal, Demo 3: deploy   | 8 – 11  |
| 3. DevOps i forskellige brancher            | Ingen demo. Brug DORA-tallene fra Demo 2              | 13, 14  |

Filer til denne demo: `.github/workflows/*.yml`, `scripts/dora.ps1`, `compose.devops.yaml`.

Kræver `gh` logget ind på GitHub (`gh auth status`).

# Demo 1: pipelinen (slide 8 og 9)

Vis workflowet:

````
Get-Content .github/workflows/article-api.yml
````

Peg på tre ting:

- `paths:` kun ArticleApi, dens tests og delt kode trigger pipelinen. Én pipeline pr. service, så de deployes hver for sig.
- `needs: ci` Docker-imaget bygges kun, hvis `dotnet test` består. Gaten er automatisk, ikke en person.
- `tags: ...:${{ github.run_number }}` versionsnummeret sættes af pipelinen, ikke af en udvikler.

Vis de seneste kørsler:

````
gh run list --workflow article-api.yml -L 5
````

Vis én kørsel med de to jobs:

````
gh run view 45182658793
````

Forventet: `Build and test` (41 s) og derefter `Push Docker image to ghcr` (40 s). I alt 1m26s fra push til image.

Vis, at de syv pipelines er ens bortset fra servicenavnet:

````
git diff --no-index .github/workflows/article-api.yml .github/workflows/comment-api.yml
````

# Demo 2: DORA-tal fra pipelinen (slide 10)

````
./scripts/dora.ps1
````

Henter de sidste 60 dages kørsler på main med `gh` og regner tre af de fire DORA-tal ud. "Deploy" er her et image i ghcr.

Forventet (målt 27/11):

````
Deployment frequency : 44 images i ghcr (4.9 pr. uge)
Lead time (median)   : 0.9 min fra commit til image
Pipeline (median)    : 45 s fra push til image, 0 manuelle steps
Fejlede pipelines    : 0 af 44 (0%), proxy for change failure rate
Time to restore      : kan ikke måles, vi har intet produktionsmiljø
````

Runs under 10 s tælles ikke med. De blev aldrig startet, fordi GitHub-kontoen var låst pga. billing 9.-10. november.

# Demo 3: deploy det image, pipelinen byggede (slide 11)

compose.devops.yaml kører de tre ArticleApi-kloner fra ghcr i stedet for at bygge dem lokalt. Det er samme artefakt, som
testene kørte på.

````
$env:ARTICLE_TAG = "11"
````

````
docker compose -f compose.yaml -f compose.devops.yaml up -d article-api-1 article-api-2 article-api-3
````

Henter `ghcr.io/ahsm123/happy-headlines-article-api:11` og starter de tre kloner med det.

Vis, at de kører fra ghcr-imaget:

````
docker compose -f compose.yaml -f compose.devops.yaml images article-api-1 article-api-2 article-api-3
````

Vis, at systemet svarer:

````
Invoke-RestMethod "http://localhost:8080/api/v1/latest/articles?count=5"
````

Pointen: deploy er ét kommando med et versionsnummer, og rollback er samme kommando med det forrige nummer. Men det er
stadig en person, der kører den. Det er det manuelle step, der er tilbage.

# Cleanup

````
Remove-Item Env:ARTICLE_TAG
````

````
docker compose -f compose.yaml up -d --build article-api-1 article-api-2 article-api-3
````

Går tilbage til lokalt byggede ArticleApi-kloner.
