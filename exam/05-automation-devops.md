# Før eksamen (én gang)

GitHub → repo → Settings → Actions → Runners → New self-hosted runner. Vælg OS og følg kommandoerne (download, `config`, `run`). Lad runneren køre i en terminal under demoen.

````
gh variable set DEPLOY --body true
````

Deploy-jobbet i `.github/workflows/article-api.yml` kører kun, når `DEPLOY` er `true`. Ellers ville pipelinen hænge og vente på en runner, når ingen maskine er online. Slå det fra efter eksamen med `gh variable delete DEPLOY`.

# Kør compose

````
docker compose -p happy-headlines up -d --build
````

Hele systemet skal køre under projektnavnet `happy-headlines`, ellers kan deploy-jobbet ikke finde `article-lb` og databaserne.

# Seed artikler

````
@'
INSERT INTO "Articles" ("Id","Title","Content","Author","PublishDate","Region")
SELECT gen_random_uuid(), 'Title ' || i, repeat('x', 2000), 'seed', now() - i * interval '1 minute', 3
FROM generate_series(1, 100) i;
'@ | docker compose exec -T europe-db psql -U postgres -d articledb
````

Lægger 100 artikler i Europes database, så latest-endpointet har noget at returnere.

# Vis udgangspunktet

````
docker compose ps article-api-1 article-api-2 article-api-3 --format "table {{.Name}}\t{{.Image}}\t{{.RunningFor}}"
````

Forventet: alle tre kører på det lokalt byggede image (`happy-headlines-article-api-1` osv.).

# Vis pipelinen (koden)

`.github/workflows/article-api.yml`: `ci` (dotnet test) → `push_to_registry` (image til ghcr, tag = `run_number`) → `deploy`.

- `paths:`: pipelinen kører kun, når ArticleApi er ændret
- `needs:`: hvert job kører kun, hvis det forrige er grønt
- `max-parallel: 1` i `deploy`: én instans ad gangen (rolling). Fejler én, annulleres resten.
- Deploy pr. instans: skift image → vent på `/health` → `nginx -s reload` (nginx skal slå den nye containers IP op)
- `compose.deploy.yaml`: samme compose, men med image fra ghcr i stedet for lokal build
- `--no-deps`: kun article-api genstartes, ikke databaserne

# Grøn pipeline deployer rolling

Lav en lille ændring i ArticleApi, fx en kommentar i `Program.cs`, og push:

````
git commit -am "chore: trigger deploy demo"
git push
````

Start k6 med det samme i en anden terminal:

````
Get-Content scripts/k6-deploy.js | docker run --rm -i --network happy-headlines_default grafana/k6 run -
````

Sender 20 req/s mod `article-lb` i 3 minutter, mens pipelinen deployer.

Se på:

- GitHub → Actions: `Build and test` → `Push Docker image to ghcr` → `Deploy article-api-1` → `-2` → `-3`, én ad gangen
- `docker compose ps` (kommandoen ovenfor): én container ad gangen skifter til `ghcr.io/ahsm123/happy-headlines-article-api:<run>`
- k6 `http_req_failed`

Forventet: alle tre kører på det nye image uden flere manuelle steps efter `git push`. `http_req_failed` er 0 %, fordi nginx sender trafikken til de to andre, mens én bliver skiftet ud.

Målt (dato): http_reqs ___ · http_req_failed ___ · deploy tog ___

# Rød pipeline stopper deploy

I `src/HappyHeadlines.ArticleApi/Services/ArticleService.cs` → `FetchLatestFromRegions`, den sidste `OrderByDescending` (efter `SelectMany`):

````
.OrderByDescending(a => a.PublishDate)   →   .OrderBy(a => a.PublishDate)
````

En realistisk bug: de ældste artikler kommer først.

````
git commit -am "feat: demo of failing pipeline"
git push
````

Forventet (verificeret lokalt med `dotnet test`):

- `Build and test` er rød: `Latest_MergesRegions_NewestFirst`, `Assert.Equal() Failure: Values differ`
- `Push Docker image to ghcr` og `Deploy` bliver skipped
- `docker compose ps`: de samme containere som før. Bug'en nåede aldrig produktion.

# Rollback

````
$env:ARTICLE_TAG = "<tidligere run_number>"
docker compose -p happy-headlines -f compose.yaml -f compose.deploy.yaml up -d --no-deps --no-build --pull always article-api-1 article-api-2 article-api-3
docker compose -p happy-headlines exec article-lb nginx -s reload
````

Hvert image har sit eget tag, så rollback betyder, at vi deployer et ældre run-nummer. Der er ingen automatisk rollback i pipelinen.

# Cleanup

````
git revert HEAD --no-edit
git push
````

Fjerner bug'en. Det starter en ny grøn pipeline, som deployer den rettede version.

````
@'
DELETE FROM "Articles" WHERE "Author" = 'seed';
'@ | docker compose exec -T europe-db psql -U postgres -d articledb
````

Sletter seed-artiklerne fra Europes database.

````
docker compose -p happy-headlines up -d --build article-api-1 article-api-2 article-api-3
````

Går tilbage til lokalt byggede images.
