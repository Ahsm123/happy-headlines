# Demo 04: Green Architecture Framework (index på PublishDate)

Kør alt fra repo-roden i PowerShell.

## Før eksamen

1. **Start systemet.** ArticleApi kører migrationerne ved opstart, så `IX_Articles_PublishDate` findes i hver regions database.
   ```powershell
   docker compose up -d --build
   ```
   Vent, til `docker compose ps` viser alt som running.

2. **Kør demoen to gange og genmål.** Første kørsel er kold, så brug tallene fra anden kørsel.
   ```powershell
   .\exam\04-green-architecture-framework\demo.ps1
   ```
   Forventet: under `=== 1 - UDEN INDEX ===` står `Parallel Seq Scan` og `Sort`, og under `=== 2 - MED INDEX ===` står `Index Scan Backward using "IX_Articles_PublishDate"`.

3. **Skriv tallene ind i pp'en** (alle steder, der står `[genmåles]`):
   - Slide 6, FØR-kortet: `shared hit=` (+ evt. `read=`) på `Limit`-linjen (pages) og `Execution Time` (ms) under UDEN INDEX.
   - Slide 6, EFTER-kortet: de samme to tal under MED INDEX.
   - Slide 6 og 8: titlen/linjen "1.466 → 3 pages", hvis dine pages er anderledes.

4. **Åbn i VS Code:** `src/HappyHeadlines.ArticleApi/Data/ArticleDbContext.cs` (linjen `HasIndex(a => a.PublishDate)`).

## Under eksamen

5. **Vis koden kort.** Én linje i `OnModelCreating`: `HasIndex(a => a.PublishDate)`. Ingen query er ændret.

6. **Kør demoen** (ca. 10-20 s).
   ```powershell
   .\exam\04-green-architecture-framework\demo.ps1
   ```
   Peg på:
   - **1 · Planen:** `Parallel Seq Scan` + `Sort` uden index, `Index Scan Backward` med index.
   - **2 · Buffers:** `shared hit=` på `Limit`-linjen. Mange pages uden index, få med.
   - **3 · Execution Time:** ms falder fra tiere til under 1.

7. **Hvis demoen fejler:** gå tilbage til pp'en, slide 6 (Resultat).

8. **Kun hvis eksaminator spørger til logging:** slå SubscriberService til, publicér en artikel og vis den ene log message i Seq.
   ```powershell
   docker compose -f compose.yaml -f exam/04-green-architecture-framework/compose.gaf.yaml up -d newsletter-api
   Invoke-RestMethod -Method Post "http://localhost:8084/api/v1/publications" -ContentType "application/json" -Body '{"title":"GAF demo","content":"Green architecture","author":"demo","region":"Europe"}'
   ```
   Åbn http://localhost:5342 og søg efter `SubCount is not null`. Forventet: én linje `Article: GAF demo was sent to ... subscribers in Europe`, uden e-mails. `SubscriberClient` er en fake, så antallet er lille.

## Oprydning

9. **Seed-data rydder `demo.ps1` selv op.** Hvis du kørte trin 8, så slet demo-artiklen:
   ```powershell
   "DELETE FROM `"Articles`" WHERE `"Author`" = 'demo';" | docker compose exec -T europe-db psql -U postgres -d articledb
   ```

10. **Gå tilbage til normal compose** (SubscriberService slået fra).
    ```powershell
    docker compose -f compose.yaml up -d newsletter-api
    ```
