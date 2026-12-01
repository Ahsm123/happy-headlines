# Demo 01: asynkron design

Kør alt fra repo-roden i PowerShell.

## Før eksamen

1. **Start systemet med 1 CPU på ArticleApi.**
   ```powershell
   docker compose -f compose.yaml -f compose.loadtest.yaml up -d --build
   ```
   Vent, til `docker compose ps` viser `article-api-1` som running.

2. **Seed 1000 artikler**, så endpointet har noget at hente.
   ```powershell
   @'
   INSERT INTO "Articles" ("Id","Title","Content","Author","PublishDate","Region")
   SELECT gen_random_uuid(), 'Title ' || i, repeat('x', 2000), 'seed', now() - i * interval '1 minute', 3
   FROM generate_series(1, 1000) i;
   '@ | docker compose exec -T europe-db psql -U postgres -d articledb
   ```
   Forventet: `INSERT 0 1000`.

3. **Prøvekør demoen én gang**, så images er hentet og alt er varmt.
   ```powershell
   .\exam\01-async-design\demo.ps1
   ```

4. **Åbn i VS Code:** `src/HappyHeadlines.ArticleApi/Controllers/DemoController.cs`.

## Under eksamen

5. **Vis koden** i `DemoController.cs`. Peg på `ExecuteSqlRaw` mod `ExecuteSqlRawAsync` og `ToList` mod `ToListAsync`.

6. **Kør demoen** (ca. 75 s: genstart + 30 s sync + genstart + 30 s async).
   ```powershell
   .\exam\01-async-design\demo.ps1
   ```
   Peg på for SYNC og ASYNC:
   - `http_reqs`: tallet med `/s` er requests pr. sekund. Async er cirka 3× højere.
   - `http_req_duration`: `p(95)`. Async er markant lavere.
   - `threads`: `max`. Sync bruger mange flere threads.

7. **Hvis demoen fejler:** gå tilbage til pp'en, slide 5 (Resultat).

## Oprydning

8. **Slet seed-data.**
   ```powershell
   "DELETE FROM `"Articles`" WHERE `"Author`" = 'seed';" | docker compose exec -T europe-db psql -U postgres -d articledb
   ```

9. **Stop systemet.**
   ```powershell
   docker compose -f compose.yaml -f compose.loadtest.yaml down
   ```
