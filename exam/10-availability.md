# Oversigt

| Underspørgsmål                                   | Kør / vis                                         | Slide   | Tid   |
|--------------------------------------------------|---------------------------------------------------|---------|-------|
| 1. Availability, skaleringsprincipper og kuben   | Ingen demo                                        | 1 – 5   | 5 min |
| 2. Mekanismer under stigende trafik              | Live: dræb article-api-1 under load (A og B)      | 6 – 10  | 5 min |
| 3. Arkitekturvalg der sænker availability        | Vis koden: `ArticleService.cs`, `ArticleCache.cs` | 11 – 14 | 5 min |

15 min i alt. Slide 15 (kilder) og 16 (backup: regnestykker) bruges kun i eksaminationen. Talenoterne med tider
står i slidenoterne.

Slides: `10-availability.pptx` (ligger i Downloads, ikke i repoet). Filer til denne demo: `compose.availability.yaml`, `nginx/article.availability.conf`,
`scripts/availability.js`, `scripts/availability.ps1`.

# Tidsplan

## Del 1: teori (5 min)

| Slide | Indhold                                          | Tid  |
|-------|--------------------------------------------------|------|
| 1 – 2 | Titel og overblik                                | 0:40 |
| 3     | Tid- og request-baseret availability, nierne     | 1:10 |
| 4     | Serie vs. parallel: 0,99⁸ og 1 − 0,01³           | 1:10 |
| 5     | X, Y og Z: hvad hver akse gør for availability   | 2:00 |

## Del 2: demo (5 min)

| Slide | Indhold                                          | Tid  |
|-------|--------------------------------------------------|------|
| 6     | Seks mekanismer, to vises live                   | 1:00 |
| 7     | Opsætning og nginx-config                        | 1:00 |
| 8     | Live: kørsel A og B                              | 2:00 |
| 9     | Resultat: 60,9 % mod 100 %, max 1,1 s            | 1:00 |
| 10    | Grænser for failover + fund: nginx og gamle IP'er | 0:45 |

Slide 10 kan forkortes. Er du bagud, så tag kun fundet: "nginx huskede gamle IP'er, og availability faldt til 29 %,
selvom to sunde kloner kørte."

## Del 3: kritisk vurdering (5 min)

| Slide | Indhold                                          | Tid  |
|-------|--------------------------------------------------|------|
| 11    | Scatter-gather over 8 shards og Redis uden fallback | 1:45 |
| 12    | SPOF-kort                                        | 1:00 |
| 13    | Retries, kold cache, kompleksitet                | 1:00 |
| 14    | Konklusion                                       | 0:30 |

# Kør compose

Hver ArticleApi-klon får 1 CPU, og nginx får `nginx/article.availability.conf`, hvor failover står eksplicit
(`max_fails=1 fail_timeout=10s`, `proxy_connect_timeout 1s`, `proxy_next_upstream error timeout http_502 http_503`,
`proxy_next_upstream_tries 2`) og `resolver 127.0.0.11` + `resolve`, så nginx følger Docker-DNS. max_fails/fail_timeout
er nginx' egne defaults, men skrevet ud, så de kan vises.

````
docker compose -f compose.yaml -f compose.availability.yaml up -d --build
````

Kør det inden eksamen, så containerne er varme. Varm cachen én gang:

````
Invoke-WebRequest -UseBasicParsing "http://localhost:8080/api/v1/latest/articles?count=50" | Select-Object StatusCode
````

# Scriptet

`scripts/availability.ps1` starter k6 (`scripts/availability.js`: ramping-arrival-rate 50 → 400 req/s over 60 s),
venter til k6 har skrevet sin første måling, dræber `article-api-1` efter 20 s med `docker kill` og starter den igen
efter 40 s med `docker start`. Til sidst printes availability pr. 5 sekunder og i alt ud fra k6's CSV-output
(`http_req_failed`). CSV'en lægges i `$env:TEMP\availability`.

# Kørsel A: én instans, ingen redundans

````
./scripts/availability.ps1 -Url "http://article-api-1:8080/api/v1/latest/articles?count=50"
````

# Kørsel B: gennem nginx (X-aksen)

````
./scripts/availability.ps1
````

Vent ca. 10 sekunder mellem kørslerne, så article-api-1 er helt oppe igen.

# Aflæs

- Tabellen pr. 5 sekunder: kørsel A falder til 0 %, mens instansen er død, og er først oppe et par sekunder efter
  `docker start` (applikationen skal boote = MTTR).
- `http_req_failed`: availability = 1 − http_req_failed.
- `http_req_duration max`: i B koster failover latency (connect-timeout 1 s), ikke fejl.

Målt 30-11-2026:

|                    | A: én instans       | B: tre kloner bag nginx |
|--------------------|---------------------|-------------------------|
| requests           | 11.891              | 13.499                  |
| fejl               | 4.654               | 0                       |
| availability       | 60,9 %              | 100 %                   |
| http_req_duration  | max 5,09 s (timeout)| max 1,1 s               |
| nede               | ca. 25 s            | 0 s                     |

Pr. 5 s for A: 100 · 100 · 100 · 100 · 81,5 · 0 · 0 · 0 · 0 · 64,6 · 100 · 100 (%). B lå på 100 % i alle intervaller.

# Fund: nginx huskede gamle IP'er

Første version af `nginx/article.availability.conf` havde ikke `resolver`/`resolve`. Open source nginx slår så
hostnavne op én gang ved opstart. En anden runbook genskabte article-api-2 og -3 med nye IP'er, mens nginx kørte
videre med de gamle. Kun article-api-1 virkede reelt, og da den blev dræbt, gav kørsel B 9.268 fejl ud af 13.100,
altså 29,3 % availability, selvom to sunde kloner kørte (målt 30-11-2026). Med `resolver 127.0.0.11 valid=5s` og `zone`
+ `resolve` på server-linjerne (open source fra nginx 1.27.3) gav samme test 0 fejl. Redundans virker kun, hvis
load balanceren kan se klonerne.

# Vis i koden (del 3)

- `src/HappyHeadlines.ArticleApi/Services/ArticleService.cs` → `FetchLatestFromRegions`: `Task.WhenAll` over alle 8
  regioner. Én shard nede = hele kaldet fejler, så availability ≈ A_shard⁸.
- `src/HappyHeadlines.ArticleApi/Caching/ArticleCache.cs` → `GetLatestAsync`: ingen try/catch om Redis. Redis
  (`my-redis`, én container) er en hård afhængighed for alle tre kloner.
- `compose.yaml`: én `article-lb`, én `redis`, én `rabbitmq`.

# Hvis demoen driller

- **Andre compose-overrides overskriver**: kører en anden runbook (fx `compose.virtualisering.yaml`) `up` eller
  `--force-recreate` på article-api, bliver containerne genskabt midt i testen. Kør `docker compose -f compose.yaml -f
  compose.availability.yaml up -d` igen lige før.
- **Kørsel A starter med fejl**: article-api-1 er ikke færdig med at boote. Vent og kør igen.
- Ellers: brug slide 9 og den optagede video.

# Hvis censor spørger: svar til de oplagte spørgsmål

- **Hvorfor request-baseret og ikke tidsbaseret?** Med flere instanser er systemet sjældent helt oppe eller helt nede.
  Google SRE kap. 3 anbefaler andelen af succesfulde requests. Det er også det, brugeren mærker.
- **Hvorfor 0 fejl, når en instans dør midt i requests?** GET er idempotent, så nginx sender den fejlede request videre
  til næste server (`proxy_next_upstream error timeout`). Det kan nginx kun, hvis intet er sendt til klienten endnu.
  POST prøves ikke igen.
- **Hvad hvis trafikken havde været højere?** Så havde de to resterende instanser været overbelastet, og fejlene var
  kommet som timeouts i stedet. N+1 skal regnes ind i headroom (spm. 4: én instans ≈ 900 req/s).
- **Er load balanceren ikke selv en SPOF?** Jo. Redundans flytter SPOF'en ét lag op. I produktion: to LB'er med
  failover (fx en managed LB eller DNS med flere adresser).
- **Hvordan ville du rette scatter-gather?** Returnér delvise resultater fra de shards, der svarer, med en timeout pr.
  shard (graceful degradation, SRE kap. 22), og fang Redis-fejl, så man falder tilbage til databasen.
- **Hvad siger AoS?** Kap. 12: N+1 design, isolate faults, design for multiple live sites, design to be disabled.
  Kap. 21: swim lanes / fault isolation. Kap. 22–24: X, Y og Z. Tjek sidetal i din udgave inden eksamen.
- **Hvorfor ikke bare gå efter 99,999 %?** SRE kap. 3: hver ekstra ni kan koste 100x mere. Målet skal sættes efter, hvad
  nedetid koster forretningen.

# Cleanup

Gå tilbage til den normale compose:

````
docker compose -f compose.yaml up -d
````
