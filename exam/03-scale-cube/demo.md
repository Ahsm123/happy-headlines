# Demo 03: skaleringskuben (X + Z)

Kør alt fra repo-roden i PowerShell.

## Før eksamen

1. **Start systemet med CPU-loft og tunet nginx.**
   ```powershell
   docker compose -f compose.yaml -f compose.headroom.yaml -f compose.scalecube.yaml up -d --build
   ```
   `compose.headroom.yaml` giver nginx en config med flere forbindelser og keepalive. `compose.scalecube.yaml` giver hver ArticleApi-klon en halv CPU, så forskellen på 1 og 3 kloner kan ses på en laptop. Vent, til `docker compose ps` viser alt som running.

2. **Seed 1000 artikler i Europe** med faste id'er, så k6 kan slå tilfældige artikler op.
   ```powershell
   @'
   INSERT INTO "Articles" ("Id","Title","Content","Author","PublishDate","Region")
   SELECT ('00000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid, 'Title ' || i, repeat('x', 2000), 'seed', now() - i * interval '1 minute', 3
   FROM generate_series(1, 1000) i
   ON CONFLICT DO NOTHING;
   '@ | docker compose exec -T europe-db psql -U postgres -d articledb
   ```
   Forventet: `INSERT 0 1000`. `Region = 3` er Europe.

3. **Find raten.** Kør demoen med stigende rate, fx 200, 400, 600.
   ```powershell
   .\exam\03-scale-cube\demo.ps1 -Rate 400
   ```
   Kør hver rate to gange og brug anden kørsel (første er kold). Vælg den rate, hvor 1 klon giver ✗ ved `p(95)<200` og 3 kloner giver ✓. Skriv den ind som standard i `demo.ps1` (linjen `param([int]$Rate = 400)`).

4. **Skriv tallene ind i pp'en** (fra anden kørsel med den valgte rate):
   - Slide 5, venstre kort: `p(95)` og `http_reqs` (/s) for 1 klon.
   - Slide 5, højre kort: `p(95)` og `http_reqs` (/s) for 3 kloner.
   - Slide 5, linjen under kortene: CPU % for `europe-db` fra trin 3 i demoen.
   - Slide 2, "vores: [måles]": den højeste rate, hvor 3 kloner stadig giver ✓ og `dropped_iterations` ikke vises. Det er maks. kapacitet.

5. **Åbn i VS Code:** `nginx/article.headroom.conf` (upstream med tre servere) og `src/HappyHeadlines.ArticleApi/Data/Coordinator.cs`.

## Under eksamen

6. **Vis koden kort.** `upstream article` med tre servere er X. `GetConnectionString($"Database{region}")` i `Coordinator.cs` er Z.

7. **Kør demoen** (ca. 70 s: 30 s én klon + 30 s tre kloner + opstart).
   ```powershell
   .\exam\03-scale-cube\demo.ps1
   ```
   Peg på:
   - **1 · Én klon:** ✗ ved `p(95)<200`, og evt. `dropped_iterations`. Én instans kan ikke følge med.
   - **2 · Tre kloner:** ✓ ved samme rate. nginx fordeler på tre kloner. Det er X.
   - **3 · CPU:** de tre `article-api` deler CPU'en, `europe-db` arbejder, og `asia-db` er næsten 0 %. Regionen i URL'en vælger databasen. Det er Z.

8. **Hvis demoen fejler:** gå tilbage til pp'en, slide 5 (Resultat).

## Oprydning

9. **Slet seed-data.**
   ```powershell
   "DELETE FROM `"Articles`" WHERE `"Author`" = 'seed';" | docker compose exec -T europe-db psql -U postgres -d articledb
   ```

10. **Gå tilbage til normal compose** (uden CPU-loft og med standard-nginx).
    ```powershell
    docker compose -f compose.yaml up -d
    ```
