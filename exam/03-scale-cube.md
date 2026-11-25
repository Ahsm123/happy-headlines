# Kør compose

compose.scalecube.yaml giver hver ArticleApi-replica en halv CPU, så forskellen på 1 og 3 replicas kan ses på en laptop.

````
docker compose -f compose.yaml -f compose.scalecube.yaml up -d --build
````

Starter hele systemet med CPU-loftet lagt oven på compose.yaml. Tre ArticleApi-kloner står bag nginx (`article-lb`), og hver region har sin egen database.

# Seed artikler

````
@'
INSERT INTO "Articles" ("Id","Title","Content","Author","PublishDate","Region")
SELECT ('00000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'Title ' || i, repeat('x', 2000), 'seed', now() - i * interval '1 minute', 3
FROM generate_series(1, 1000) i
ON CONFLICT DO NOTHING;
'@ | docker compose exec -T europe-db psql -U postgres -d articledb
````

Lægger 1000 artikler i Europes database med faste id'er, så k6 kan slå tilfældige artikler op. `Region = 3` er Europe i enum'en.

# Find navn på netværket

````
docker network ls
````

k6-containeren skal på samme netværk som systemet (`happy-headlines_default`) for at kunne kalde `article-lb` ved navn.

# Én replica (kun x = 1)

````
docker compose stop article-api-2 article-api-3
````

Stopper to af de tre kloner. nginx har stadig alle tre i sin upstream, men får connection refused på de stoppede og sender videre til `article-api-1`. Genstart ikke `article-lb`, mens de er stoppet: nginx kan så ikke slå navnene op og starter ikke.

# Find maks. kapacitet for én replica

````
Get-Content scripts/k6-scale.js | docker run --rm -i --network happy-headlines_default -e RATE=100 grafana/k6 run -
````

Sender en fast rate af GET-kald (`constant-arrival-rate`) mod en tilfældig Europe-artikel i 30 s. Gentag med `RATE=200`, `RATE=400` osv.

Se på:

- `http_req_duration`: p95. Tærsklen er 200 ms, og k6 viser ✓ eller ✗.
- `dropped_iterations`: kald k6 ikke nåede at sende, fordi systemet ikke kunne følge med.
- `http_reqs`: request pr. sekund, der faktisk blev svaret.

Den højeste rate med ✓ og ingen `dropped_iterations` er maks. kapacitet for én replica. Den bruges i headroom-regnestykket på slide 4.

Forventet: en rate, hvor én replica giver ✗. Den bruges i resten af demoen.

# Tre replicas (x = 3)

````
docker compose start article-api-2 article-api-3
````

Starter de to kloner igen. nginx sender til dem igen, når de svarer.

````
Get-Content scripts/k6-scale.js | docker run --rm -i --network happy-headlines_default -e RATE=<samme rate> grafana/k6 run -
````

Samme rate som den, der gav ✗ før.

Forventet: ✓ og lavere p95. Klonerne er stateless, så nginx kan fordele kaldene frit. Det er x-aksen.

# Vis fordelingen (x og z)

Kør testen igen og hold øje med CPU i en anden terminal imens:

````
docker stats $(docker compose ps -q article-api-1 article-api-2 article-api-3 europe-db asia-db)
````

Viser CPU og hukommelse pr. container live. Stop med Ctrl+C.

Forventet:

- De tre `article-api` deler CPU-forbruget nogenlunde ligeligt. Det er x-aksen.
- `europe-db` arbejder, mens `asia-db` er i ro. Kaldene bærer regionen i URL'en, og `Coordinator` vælger databasen ud fra den. Det er z-aksen.

# Hot shard (til kritikken)

````
Get-Content scripts/k6-scale.js | docker run --rm -i --network happy-headlines_default -e RATE=<høj rate> grafana/k6 run -
````

Skru raten op, til det går galt, mens `docker stats` kører. Al lasten går til Europe, så `europe-db` bærer det hele, uanset hvor mange kloner der står foran. Z-aksen deler data efter region, ikke efter last. En hot region bliver en hot shard.

# Latest er scatter-gather (til kritikken)

````
docker compose exec redis redis-cli -a kalo DEL ArticleApilatest
````

Sletter den cachede Latest-liste, så næste kald går til databaserne.

````
Invoke-RestMethod "http://localhost:8080/api/v1/latest/articles?count=10"
````

Henter de nyeste artikler fra alle 8 regioner. Med én database var det én forespørgsel. Med z-aksen er det 8 forespørgsler, som ArticleApi selv fletter og sorterer.

# Cleanup

````
@'
DELETE FROM "Articles" WHERE "Author" = 'seed';
'@ | docker compose exec -T europe-db psql -U postgres -d articledb
````

Sletter seed-artiklerne fra Europes database.

````
docker compose up -d article-api-1 article-api-2 article-api-3
````

Genstarter de tre kloner uden overlayet, altså uden CPU-loft.
