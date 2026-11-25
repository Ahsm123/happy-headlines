# Kør compose

compose.faultisolation.yaml skruer ned for circuit breakeren (1 s timeout, 1 retry, åbner efter 4 forsøg, åben i 15 s), så den kan ses live.

````
docker compose -f compose.yaml -f compose.faultisolation.yaml up -d --build
````

Starter hele systemet med demo-værdierne lagt oven på compose.yaml. `-d` kører i baggrunden, og `--build` bygger images på ny.

# Find navn på netværket

````
docker network ls
````

Viser Docker-netværkene. k6-containeren skal på samme netværk som systemet (`happy-headlines_default`) for at kunne kalde `comment-api` ved navn.

# Åbn Seq

http://localhost:5342

# Kør test (baseline)

````
Get-Content scripts/k6-comments.js | docker run --rm -i --network happy-headlines_default grafana/k6 run --quiet -
````

Sender k6-scriptet ind i en midlertidig k6-container (`--rm` sletter den bagefter), som laver 10 POST-kald mod CommentApi. `--quiet` skjuler k6's opsummering, så kun én linje pr. kald står tilbage.

Forventet: alle `201`, få ms, `isFiltered=true`.

# Slå ProfanityApi ned

````
docker compose pause profanity-api
````

Fryser containeren. Den er stadig på netværket, men svarer ikke, så kaldene hænger, indtil de rammer timeout. Det ligner en overbelastet service mere end `stop`, hvor kaldet fejler med det samme.

# Kør test igen

````
Get-Content scripts/k6-comments.js | docker run --rm -i --network happy-headlines_default grafana/k6 run --quiet -
````

Samme 10 kald, nu mens ProfanityApi hænger.

Forventet (målt 24/11):

- #1–#3: ca. 2 200 ms. Timeout (1 s) + retry + timeout, og så fallback. Breakeren tæller fejlene.
- #4–#10: ca. 10 ms. Breakeren er åben og afviser med det samme.
- Alle `201` og `isFiltered=false`. CommentApi giver aldrig 500.

# Vis i Seq

````
EventName = 'OnCircuitOpened'
````

Polly logger her, at breakeren gik fra lukket til åben.

````
@Message like '%ProfanityApi unavailable%'
````

Vores egen advarsel fra catch-blokken i CommentService: kommentaren blev gemt ufiltreret.

# Artikler virker stadig

````
Invoke-RestMethod "http://localhost:8080/api/v1/latest/articles?count=5"
````

Kalder ArticleApi gennem nginx. Den svarer normalt, fordi article-lanen ikke afhænger af ProfanityApi.

# Start ProfanityApi igen

````
docker compose unpause profanity-api
````

Vækker containeren igen. Vent 15 s (BreakDuration). Så går breakeren i half-open, prøver ét kald og lukker, når det lykkes. Kør testen igen. Forventet: `isFiltered=true`.

# Latest uden fallback

````
Invoke-RestMethod "http://localhost:8080/api/v1/latest/articles?count=10"
````

Henter de nyeste artikler fra alle 8 regioner. Virker. Uden `count` returneres en tom liste.

````
docker compose stop asia-db
````

Stopper Asiens database, så én region er nede.

````
docker compose exec redis redis-cli -a kalo DEL ArticleApilatest
````

Sletter den cachede Latest-liste i Redis. `exec redis` kører kommandoen inde i Redis-containeren, `redis-cli` er Redis' kommandolinje, `-a kalo` er password, og `DEL` sletter nøglen. Nøglen hedder `ArticleApilatest`, fordi ArticleApi sætter `ArticleApi` foran sine nøgler. Uden det her svarer Latest fra cachen i op til 5 min, og fejlen kan ikke ses.

````
Invoke-RestMethod "http://localhost:8080/api/v1/latest/articles?count=10"
````

Cachen er tom, så ArticleApi spørger alle 8 databaser. Forventet: 500, fordi `Task.WhenAll` kaster, når én region fejler.

````
Invoke-RestMethod "http://localhost:8080/api/v1/regions/Europe/articles"
````

Henter kun Europes artikler. Forventet: 200. Data er isoleret, men Latest-funktionen er ikke.

# Cleanup

````
docker compose start asia-db
````

Starter Asiens database igen.

````
@'
DELETE FROM "Comments" WHERE "CommentText" = 'k6 demo';
'@ | docker compose exec -T comment-db psql -U postgres -d commentdb
````

Sletter testkommentarerne fra k6 i comment-databasen. `-T` er nødvendig, når SQL sendes ind via pipe.

````
docker compose up -d comment-api
````

Genstarter comment-api uden overlayet, altså med standardværdierne (10 s timeout, 3 retries, åbner efter 100 forsøg på 30 s).
