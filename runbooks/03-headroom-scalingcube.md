# Oversigt

| Underspørgsmål                         | Kør / vis                                    | Slide  |
|----------------------------------------|----------------------------------------------|--------|
| 1. Headroom og kapacitetsplanlægning   | Test 1: max kapacitet på én instans          | 4, 10  |
| 2. To akser løser et skaleringsproblem | Test 2: samme test gennem nginx (X + Z)      | 8 – 11 |
| 3. Kompromiser ved z-akse-skalering    | Test 3: docker stats + vis koden             | 13, 14 |

Filer til 03: `compose.headroom.yaml`, `nginx/article.headroom.conf`, `scripts/headroom.js`.

# Kør compose

Alle tre article-api får 1 CPU, og nginx får `worker_connections 4096` og keepalive.

````
docker compose -f compose.yaml -f compose.headroom.yaml up -d --build
````

# Seed artikler

````
@'
INSERT INTO "Articles" ("Id","Title","Content","Author","PublishDate","Region")
SELECT gen_random_uuid(), 'Title ' || i, repeat('x', 2000), 'seed', now() - i * interval '1 minute', 3
FROM generate_series(1, 1000) i;
'@ | docker compose exec -T europe-db psql -U postgres -d articledb
````

# Varm cachen

Seneste artikler hentes fra alle 8 shards og caches i Redis i 5 min. Kald den én gang efter seed, så testen måler
API'et og ikke scatter-gather.

````
Invoke-WebRequest -UseBasicParsing "http://localhost:8080/api/v1/latest/articles?count=50" | Select-Object StatusCode
````

# k6 script

````
import http from 'k6/http';
export const options = {
    scenarios: {
        load: {
            executor: 'constant-arrival-rate',
            rate: Number(__ENV.RATE),
            timeUnit: '1s',
            duration: '30s',
            preAllocatedVUs: 200,
            maxVUs: 2000,
        },
    },
    summaryTrendStats: ['avg', 'p(95)', 'max'],
};
export default function () {
    http.get(__ENV.URL);
}
````

# Varm op

Genstart ikke mellem runs. Lige efter en genstart svinger tallene meget (JIT, connection pools), og nginx får
`Connection refused`, før API'erne er klar. Kør hver test én gang som opvarmning og brug anden kørsel.

# Test 1: max kapacitet på én instans (spørgsmål 1)

RATE ligger over hvad én instans kan nå, så http_reqs viser max kapacitet. Det tal går ind i headroom-regnestykket.

````
Get-Content scripts/headroom.js | docker run --rm -i --network happy-headlines_default -e RATE=2000 -e URL="http://article-api-1:8080/api/v1/latest/articles?count=50" grafana/k6 run -
````

Headroom ud fra målingen:

````
brugbar kapacitet  = max kapacitet × (1 − buffer)
time-to-exhaustion = (brugbar kapacitet − nuværende load) / vækst pr. måned
lead-time          = time-to-exhaustion − time-to-implement
````

# Test 2: samme test gennem nginx (spørgsmål 2)

X-aksen: nginx fordeler på tre kloner. Z-aksen: hver klon kan nå alle 8 regionsdatabaser via Coordinator.

````
Get-Content scripts/headroom.js | docker run --rm -i --network happy-headlines_default -e RATE=4000 -e URL="http://article-lb/api/v1/latest/articles?count=50" grafana/k6 run -
````

Vis i koden: `nginx/article.conf` (upstream med tre servere) og `Data/Coordinator.cs` (connection string pr. region).

# Test 3: flaskehalsen flytter (spørgsmål 3)

Kør test 2 igen, og kør imens i en anden terminal:

````
docker stats --no-stream --format "{{.Name}} {{.CPUPerc}}"
````

Vis i koden, hvad Z koster i et system bygget til én database:

- `Services/ArticleService.cs` → `FetchLatestFromRegions`: scatter-gather over alle 8 shards, kun hurtig pga. Redis
- `Controllers/ArticlesController.cs`: region skal med i hver URL, `/api/v1/regions/{region}/articles/{id}`
- `Data/Migrations/20260922105342_UpdateArticleId.cs`: id fra int identity til Guid, fordi int kolliderer på tværs af
  shards

# Aflæs

- http_reqs: opnåede request pr. sekund
- http_req_failed: fejl, træk dem fra http_reqs
- http_req_duration: p95, er høj ved mætning, det er forventet

Målt 25-11-2026:

|                 | 1 instans (test 1) | 3 instanser bag nginx (test 2) |
|-----------------|--------------------|--------------------------------|
| http_reqs       | 865 / 950 req/s    | 1.643 / 1.761 / 1.470 req/s    |
| http_req_failed | 0 %                | 7,5 / 8,4 / 9,4 %              |
| succesfulde     | ~900 req/s         | ~1.500 req/s                   |

Test 3: alle tre article-api på ~100 % (deres 1 CPU), article-lb på ~92 % (nginx har 1 worker), seq på ~74 %.
Tre kloner giver ~1,7x, ikke 3x, fordi delte dele bliver næste flaskehals.

# Fund: nginx var flaskehals før X-aksen

Med standard-configen `nginx/article.conf` (`events {}`) har nginx 512 worker_connections og åbner en ny forbindelse
til upstream pr. request. Ved ~300 req/s kom `512 worker_connections are not enough` og op til 49 % fejl. Derfor
bruger 03 `nginx/article.headroom.conf`. Start nginx med standard-configen for at vise fundet, og kør test 2:

````
docker compose -f compose.yaml up -d article-lb
````

# Cleanup

````
DELETE FROM "Articles" WHERE "Author" = 'seed';
````

Tilbage til normal compose uden CPU-grænser:

````
docker compose -f compose.yaml up -d
````
