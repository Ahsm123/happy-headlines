# Oversigt

| Underspørgsmål                                 | Kør / vis                                    | Slide  | Tid       |
|------------------------------------------------|----------------------------------------------|--------|-----------|
| 1. Design to be monitored, metrics/logs/traces | Ingen demo                                   | 4, 5   | ca. 5 min |
| 2. Y-aksen og monitorering                     | Demo: ét publish i Seq, Prometheus og Zipkin | 7 – 9  | ca. 5 min |
| 3. Metrics fra logs og traces                  | Ingen demo. Tallene står på slides           | 11 – 13 | ca. 5 min |

Demo-delen på 5 min: slide 7 (1 min), live demo (3 min), slide 9 med MessageClient (45 s).

Filer til denne demo: `compose.monitoring.yaml`. Baggrund for tallene i kritikken: `scripts/k6-monitoring.js` og
`scripts/trace-metrics.ps1`.

# Før eksamen

compose.monitoring.yaml slår `Features:SubscriberService` til i NewsletterApi, så den logger, når en artikel publiceres.
Prometheus kører med den normale `prometheus.yml`, fordi hullet i overvågningen er en del af demoen.

````
docker compose -f compose.yaml -f compose.monitoring.yaml up -d --build
````

Tjek, at alle API'er kører (SubscriberApi crasher altid og kan ignoreres):

````
docker compose ps -a --format "table {{.Service}}\t{{.Status}}"
````

Hvis en ArticleApi er `Exited`, har den tabt kapløbet med RabbitMQ ved opstart. Start den igen, og genstart nginx, så den
slår IP'erne op på ny:

````
docker compose up -d article-api-1 article-api-2 article-api-3
````

````
docker compose restart article-lb
````

Publicér én artikel til opvarmning. Første kald efter opstart tager over 600 ms, fordi .NET og databaseforbindelserne
er kolde:

````
Invoke-RestMethod -Method Post "http://localhost:8084/api/v1/publications" -ContentType "application/json" -Body '{"title":"Opvarmning","content":"x","author":"demo","region":"Europe"}'
````

Åbn de tre faner på forhånd:

- Seq: http://localhost:5342
- Prometheus: http://localhost:9090/targets
- Zipkin: http://localhost:9411

# Demo (ca. 3 min)

## 1. Publicér (20 s)

````
Invoke-RestMethod -Method Post "http://localhost:8084/api/v1/publications" -ContentType "application/json" -Body '{"title":"Monitoring demo","content":"Design to be monitored","author":"demo","region":"Europe"}'
````

Svaret er ArticleId. 202 betyder, at artiklen ikke er gemt endnu.

## 2. Seq (60 s)

Indsæt ArticleId i søgefeltet med anførselstegn:

````
"<ArticleId>"
````

Forventet: to linjer, `Added article` fra ArticleApi og `Received article` fra NewsletterApi. PublisherApi, der oprettede
artiklen, logger ikke id'et.

Klik på en af linjerne, kopiér `@TraceId` og søg:

````
@TraceId = '<trace-id>'
````

Forventet: alle tre services, også PublisherApi's `POST /api/v1/publications ... 202`.

Peg på `Consuming ArticlePublishedEvent from article-api` og `from newsletter-api`: begge har `SourceContext =
HappyHeadlines.ServiceDefaults.MessageClient`. Loggen siger ikke, hvilken service der skrev den. Kun kønavnet gør.

## 3. Prometheus (40 s)

http://localhost:9090/targets

Forventet: kun `article-api` (3 targets) og `comment-api` (1). Publisher, Newsletter, Profanity og Draft scrapes ikke.
SubscriberApi har slet ikke `/metrics`, fordi den ikke kalder `UseServiceDefaults`.

Graph:

````
sum by (endpoint) (http_requests_received_total{job="article-api"})
````

Forventet: kun `/health` (og `api/v1/latest/articles`, hvis den er kaldt). Artiklen, ArticleApi lige har gemt, tælles
ingen steder, fordi arbejdet kom fra køen, ikke fra HTTP.

## 4. Zipkin (60 s)

Indsæt traceId i søgefeltet øverst til højre.

Forventet: én trace med tre spans:

- `publisherapi: post api/v1/publications`, ca. 10–15 ms
- `newsletterapi: consume`
- `articleapi: consume`, færdig flere gange senere end 202-svaret (84 ms og 317 ms målt 30/11)

Intet span for RabbitMQ og intet for databasen.

Gå tilbage til slides, slide 9: hvorfor kunne Zipkin samle det? Fordi MessageClient bærer trace-id'et over køen i
hånden.

## Hvis demoen fejler

Kør videoen på slide 8 og forklar trinene derfra.

# Baggrund for tallene i kritikken (køres ikke til eksamen)

Tallene på slide 11 og 12 er målt 30/11 sådan her, hvis censor spørger.

Metrics regnet ud fra traces (slide 11): kør trafik i 30 s, og regn RED, kald mellem services, tid fra publish til
gemt og andelen af `/metrics`- og `/health`-spans ud fra Zipkin:

````
Get-Content scripts/k6-monitoring.js | docker run --rm -i --network happy-headlines_default grafana/k6 run --quiet -
````

````
./scripts/trace-metrics.ps1 -Minutes 2
````

Loggen ser det, metrics og traces ikke ser (slide 12): start CommentApi med den korte circuit breaker, sæt ProfanityApi
på pause, og kør trafikken igen:

````
docker compose -f compose.yaml -f compose.faultisolation.yaml -f compose.monitoring.yaml up -d comment-api
````

````
docker compose pause profanity-api
````

````
Get-Content scripts/k6-monitoring.js | docker run --rm -i --network happy-headlines_default grafana/k6 run --quiet -
````

````
docker compose unpause profanity-api
````

Prometheus viser kun `201`, mens Seq tæller fallbacks:

````
sum by (code) (increase(http_requests_received_total{job="comment-api",endpoint="api/v1/comments"}[2m]))
````

````
select count(*) as Fallbacks from stream where @Message like 'ProfanityApi unavailable%'
````

Målt 30/11: 64 × `201`, 61 fallbacks og kun 10 fejlede kald i traces.

Logvolumen (slide 11), sæt tidsrummet i Seq til 15 min:

````
select count(*) as n from stream group by SourceContext order by n desc limit 8
````

Målt 30/11: 7.047 events, 388 fra `HappyHeadlines.*` og 1.953 fra `/metrics` og `/health`.

# Cleanup

````
@'
DELETE FROM "Articles" WHERE "Author" IN ('k6', 'demo');
'@ | docker compose exec -T europe-db psql -U postgres -d articledb
````

````
docker compose -f compose.yaml up -d newsletter-api comment-api
````
