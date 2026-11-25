# Kør compose

````
docker compose -f compose.yaml -f compose.loadtest.yaml up -d --build
````

# Seed artikler

````
@'
INSERT INTO "Articles" ("Id","Title","Content","Author","PublishDate","Region")
SELECT gen_random_uuid(), 'Title ' || i, repeat('x', 2000), 'seed', now() - i * interval '1 minute', 3
FROM generate_series(1, 1000) i;
'@ | docker compose exec -T europe-db psql -U postgres -d articledb
````

# k6 script

````
import http from 'k6/http';
import { Trend } from 'k6/metrics';
const threads = new Trend('threads');
export const options = { vus: 50, duration: '30s' };
export default function () {
  const r = http.get(`http://article-api-1:8080/demo/${__ENV.MODE}`);
  threads.add(Number(r.headers['X-Threads']));
}
````

# Find navn på netværket

````
docker network ls
````

# Genstart api'et mellem runs

````
docker compose restart article-api-1
````

# Kør test

````
Get-Content scripts/loadtest.js | docker run --rm -i --network happy-headlines_default -e MODE=sync grafana/k6 run -
````

# Gentag med MODE=async

- http_reqs: request pr. sekund
- http_req_duration: p95
- threads

# Cleanup

````
DELETE FROM "Articles" WHERE "Author" = 'seed';
````
