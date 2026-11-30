# Demo 02: fault isolation

Kør alt fra repo-roden i PowerShell.

## Før eksamen

1. **Start systemet med demo-værdierne til circuit breakeren** (1 s timeout, 1 retry, åbner efter 4 kald, åben i 15 s).
   ```powershell
   docker compose -f compose.yaml -f compose.faultisolation.yaml up -d --build
   ```
   Vent, til `docker compose ps` viser `comment-api` og `profanity-api` som running.

2. **Prøvekør demoen én gang**, så k6-imaget er hentet og alt er varmt.
   ```powershell
   .\exam\02-fault-isolation\demo.ps1
   ```
   Vent mindst 15 s bagefter, så breakeren er lukket igen, før du kører den til eksamen.

3. **Tjek Seq-linket.** Ctrl+klik på linket, som scriptet skriver til sidst:
   `http://localhost:5342/#/events?filter=EventName%20%3D%20'OnCircuitOpened'`
   Du skal se mindst én linje med `OnCircuitOpened`.
   Hvis linket ikke sætter filteret ind: åbn http://localhost:5342, skriv `EventName = 'OnCircuitOpened'` i søgefeltet og tryk Enter. Lad fanen stå åben til eksamen.

4. **Åbn i VS Code:** `src/HappyHeadlines.CommentApi/Services/CommentService.cs` (catch-blokken) og `src/HappyHeadlines.CommentApi/Program.cs` (`AddStandardResilienceHandler`).

## Under eksamen

5. **Kør demoen** (ca. 30 s).
   ```powershell
   .\exam\02-fault-isolation\demo.ps1
   ```
   Peg på:
   - `ALT VIRKER`: alle `201`, få ms, `isFiltered=true`.
   - `PROFANITY-API HÆNGER`: kald #1–#3 ca. 2 200 ms (timeout + retry). Fra ca. #4 ca. 10 ms: breakeren er åben.
   - Alle `201` og `isFiltered=false`. Aldrig `500`.
   - `ARTIKLER`: `200`. Artikel-lanen mærker intet.

6. **Vis Seq.** Ctrl+klik på linket nederst i terminalen.
   Peg på `OnCircuitOpened`: Polly logger, at breakeren åbnede.
   Vil du også vise vores egen advarsel, så skriv i søgefeltet:
   ```
   @Message like '%ProfanityApi unavailable%'
   ```

7. **Hvis demoen fejler:** gå tilbage til pp'en, slide 6 (Resultat).

## Oprydning

8. **Slet testkommentarerne fra k6.**
   ```powershell
   "DELETE FROM `"Comments`" WHERE `"CommentText`" = 'k6 demo';" | docker compose exec -T comment-db psql -U postgres -d commentdb
   ```

9. **Stop systemet.**
   ```powershell
   docker compose -f compose.yaml -f compose.faultisolation.yaml down
   ```
