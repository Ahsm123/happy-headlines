# Kør compose

compose.headroom.yaml giver hver ArticleApi-klon 1 CPU og nginx en config med `worker_connections 4096` og keepalive (`nginx/article.headroom.conf`).

````
docker compose -f compose.yaml -f compose.headroom.yaml up -d --build
````

Starter hele systemet med CPU-loftet og den tunede nginx lagt oven på compose.yaml.

# Seed artikler

````
@'
INSERT INTO "Articles" ("Id","Title","Content","Author","PublishDate","Region")
SELECT gen_random_uuid(), 'Title ' || i, repeat('x', 2000), 'seed', now() - i * interval '1 minute', 3
FROM generate_series(1, 1000) i;
'@ | docker compose exec -T europe-db psql -U postgres -d articledb
````

Lægger 1000 artikler i Europes database. `Region = 3` er Europe i enum'en.

# Varm cachen

````
Invoke-WebRequest -UseBasicParsing "http://localhost:8080/api/v1/latest/articles?count=50" | Select-Object StatusCode
````

Latest henter fra alle 8 shards og cacher resultatet i Redis i 5 minutter. Kald det én gang, så testen måler API'et og ikke scatter-gather.

# Find navn på netværket

````
docker network ls
````

k6-containeren skal på samme netværk som systemet (`happy-headlines_default`) for at kunne kalde containerne ved navn.

# Varm op

Kør hver test én gang først, og brug tallene fra anden kørsel. Lige efter en genstart svinger tallene meget (JIT, connection pools), og nginx får `Connection refused`, før API'erne er klar. Genstart ikke mellem kørslerne.

# Maks. kapacitet på én instans

````
Get-Content scripts/headroom.js | docker run --rm -i --network happy-headlines_default -e RATE=2000 -e URL="http://article-api-1:8080/api/v1/latest/articles?count=50" grafana/k6 run -
````

Sender 2000 req/s direkte til `article-api-1` i 30 s, uden om nginx. Det er mere, end én instans kan klare, så `http_reqs` viser maks. kapacitet.

Se på:

- `http_reqs`: request pr. sekund, der faktisk blev svaret
- `http_req_failed`: fejlede kald, træk dem fra `http_reqs`

Forventet (målt 25/11): ~900 req/s, 0 % fejl. Tallet bruges i headroom-regnestykket:

````
brugbar kapacitet  = maks. kapacitet × (1 − buffer)
time-to-exhaustion = (brugbar kapacitet − nuværende load) / vækst pr. måned
lead-time          = time-to-exhaustion − time-to-implement
````

# Tre instanser bag nginx (x + z)

````
Get-Content scripts/headroom.js | docker run --rm -i --network happy-headlines_default -e RATE=4000 -e URL="http://article-lb/api/v1/latest/articles?count=50" grafana/k6 run -
````

Samme test, men gennem nginx (`article-lb`), som fordeler på tre kloner. Det er x-aksen. Hver klon kan nå alle 8 regionsdatabaser via `Coordinator`. Det er z-aksen.

Vis i koden: `nginx/article.conf` (upstream med tre servere) og `Data/Coordinator.cs` (connection string pr. region).

Forventet (målt 25/11): ~1.600 req/s med 7–9 % fejl, altså ~1.500 req/s uden fejl. Tre kloner giver ~1,7x og ikke 3x.

# Flaskehalsen flytter

Kør testen gennem nginx igen, og kør imens i en anden terminal:

````
docker stats --no-stream --format "{{.Name}} {{.CPUPerc}}"
````

Viser CPU pr. container.

Forventet: alle tre `article-api` på ~100 % (af deres ene CPU), `article-lb` på ~92 % (nginx har én worker) og `seq` på ~74 %. Derfor kun ~1,7x: når API'et skaleres ud, bliver de delte komponenter (nginx, logging) den næste flaskehals.

# Hvad z-aksen koster (vis koden)

Systemet var bygget til én database. Med z-aksen:

- `Services/ArticleService.cs` → `FetchLatestFromRegions`: scatter-gather over alle 8 shards. Det er kun hurtigt, fordi Redis cacher resultatet.
- `Controllers/ArticlesController.cs`: regionen skal med i alle URL'er, `/api/v1/regions/{region}/articles/{id}`.
- `Data/Migrations/20260922105342_UpdateArticleId.cs`: id er ændret fra int identity til Guid, fordi int-id'er kolliderer på tværs af shards.

# Fund: nginx var flaskehals før x-aksen

````
docker compose -f compose.yaml up -d article-lb
````

Starter nginx med standardconfigen (`nginx/article.conf`, `events {}`). Kør testen gennem nginx igen.

Forventet: ved ~300 req/s fejler op til 49 % af kaldene med `512 worker_connections are not enough`. Standardconfigen har kun 512 forbindelser og åbner en ny forbindelse til upstream for hver request. Derfor bruger demoen `article.headroom.conf`.

# Cleanup

````
@'
DELETE FROM "Articles" WHERE "Author" = 'seed';
'@ | docker compose exec -T europe-db psql -U postgres -d articledb
````

Sletter seed-artiklerne fra Europes database.

````
docker compose -f compose.yaml up -d
````

Går tilbage til den normale compose uden CPU-loft og med standard-nginx.
