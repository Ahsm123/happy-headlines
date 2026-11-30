# Oversigt

| Underspørgsmål                                   | Kør / vis                                          | Slide   | Tid   |
|--------------------------------------------------|----------------------------------------------------|---------|-------|
| 1. VM'er vs. containers                          | Ingen demo                                         | 3 – 7   | 5 min |
| 2. Docker giver ens dev- og prod-miljø           | Demo: samme image som Development og Production    | 8 – 11  | 5 min |
| 3. Fordele og ulemper ved Docker i stor skala    | Ingen demo. Brug tallene fra demoen                | 12 – 14 | 5 min |

15 min i alt. Slide 15 (kilder) og 16 (backup: hypervisor type 1 og 2) bruges kun i eksaminationen.

Filer til denne demo: `compose.virtualisering.yaml`, `scripts/virtualisering.ps1`.

Kræver, at stakken kører (`docker compose up -d`), og at imaget er hentet på forhånd, så demoen ikke venter på
netværket:

````
docker pull ghcr.io/ahsm123/happy-headlines-article-api:11
````

# Tidsplan

## Del 1: teori (5 min)

| Slide | Indhold                                             | Tid  |
|-------|-----------------------------------------------------|------|
| 1 – 2 | Titel og overblik                                   | 0:30 |
| 3     | Hvad virtualisering er: to steder at skære          | 0:45 |
| 4     | De to stakke side om side                           | 1:15 |
| 5     | Namespaces, cgroups og image-lag                    | 1:00 |
| 6     | Sammenligning i tal                                 | 1:00 |
| 7     | Ikke enten-eller: Docker Desktop kører i en VM      | 0:30 |

## Del 2: demo (5 min)

| Slide | Indhold                                             | Tid  |
|-------|-----------------------------------------------------|------|
| 8     | Problemet: tre builds, tre forskellige images       | 0:45 |
| 9     | Dockerfilen er miljøet som kode (vis filen live)    | 1:00 |
| 10    | Byg én gang, konfigurer pr. miljø (vis override)    | 0:45 |
| 11    | Kør scriptet live og læs tabellen                   | 2:30 |

Scriptet tager ca. 30 s. Snak over det, mens det kører: "nu genstarter jeg de tre kloner med præcis samme image, kun
`ASPNETCORE_ENVIRONMENT` skifter."

## Del 3: fordele, ulemper, vurdering (5 min)

| Slide | Indhold                                             | Tid  |
|-------|-----------------------------------------------------|------|
| 12    | Fordele i stor skala                                | 1:30 |
| 13    | Ulemper i stor skala                                | 2:00 |
| 14    | Vurdering for HappyHeadlines                        | 1:30 |

Slide 12 er den, der kan skæres. Er du bagud, så sig kun: "X-aksen i scale cube bliver billig, fordi en klon er ét
image og et par sekunder."

# Demo (slide 8 – 11)

Alle kommandoer køres fra repo-roden i PowerShell.

## 1. Problemet: tre lokale builds (slide 8)

````
docker image ls --format "{{.Repository}} {{.ID}} {{.Size}}" | Select-String article-api
````

Forventet (målt 30/11):

````
happy-headlines-article-api-1 9e11a848c022 361MB
happy-headlines-article-api-2 eb72e0a2a2d6 361MB
happy-headlines-article-api-3 6f9ce6575398 361MB
ghcr.io/ahsm123/happy-headlines-article-api dcdb78a74487 384MB
````

`compose.yaml` har `build:` på alle tre kloner, så Compose bygger tre images af samme kode. De har tre forskellige ID'er.
Det er ikke en fejl i koden, men det betyder, at vi ikke kan bevise, at de tre kloner kører det samme.

## 2. Dockerfilen er miljøet (slide 9)

````
Get-Content src/HappyHeadlines.ArticleApi/Dockerfile
````

Peg på tre ting:

- `FROM .../sdk:10.0 AS build` SDK'en findes kun i build-stadiet.
- `FROM .../aspnet:10.0` det endelige image har kun runtime. Ingen compiler i produktion.
- `COPY --from=build /app .` kun det publicerede output kommer med.

Vis, at runtime følger med imaget og ikke kommer fra værtsmaskinen:

````
dotnet --version
````

````
docker run --rm --entrypoint dotnet ghcr.io/ahsm123/happy-headlines-article-api:11 --list-runtimes
````

Forventet: værten har SDK `10.0.204` på Windows. Containeren har kun `Microsoft.AspNetCore.App 10.0.15` og
`Microsoft.NETCore.App 10.0.15` på Ubuntu 24.04. Udvikleren, CI og produktion får præcis den runtime.

## 3. Byg én gang, konfigurer pr. miljø (slide 10)

````
Get-Content compose.virtualisering.yaml
````

Peg på: `image:` er det, pipelinen byggede (`article-api.yml` tagger med `github.run_number`). `build: !reset null`
fjerner de lokale builds. Kun `ASPNETCORE_ENVIRONMENT` kommer fra `APP_ENV`.

## 4. Kør begge miljøer (slide 11)

````
./scripts/virtualisering.ps1
````

Forventet (målt 30/11):

````
Miljø       Klon           Image         Env
-----       ----           -----         ---
Development article-api-1  dcdb78a74487  Development
Development article-api-2  dcdb78a74487  Development
Development article-api-3  dcdb78a74487  Development
Development via article-lb articles: 200 openapi: 200
Production  article-api-1  dcdb78a74487  Production
Production  article-api-2  dcdb78a74487  Production
Production  article-api-3  dcdb78a74487  Production
Production  via article-lb articles: 200 openapi: 404
````

Læs tabellen sådan: samme image-ID i alle seks rækker. Forskellen mellem dev og prod er én miljøvariabel, og den
synlige effekt er, at API-dokumentationen (`MapOpenApi` i `Program.cs`) kun findes i Development.

Vil du vise det manuelt i stedet for scriptet:

````
$env:APP_ENV = "Production"; docker compose -f compose.yaml -f compose.virtualisering.yaml up -d --no-deps --force-recreate article-api-1 article-api-2 article-api-3
````

````
docker inspect --format "{{.Image}}" happy-headlines-article-api-1-1 happy-headlines-article-api-2-1 happy-headlines-article-api-3-1
````

# Hvor kommer tallene fra

Køres ikke under fremlæggelsen.

Image-lag: appen er 13,7 MB af 384 MB (slide 6 og 9):

````
docker history ghcr.io/ahsm123/happy-headlines-article-api:11 --format "{{.Size}}`t{{.CreatedBy}}" | Select-Object -First 8
````

Docker kører i en VM på Windows (slide 7):

````
docker info --format "{{.OSType}} {{.KernelVersion}} {{.OperatingSystem}}"
````

Forventet: `linux 6.6.87.2-microsoft-standard-WSL2 Docker Desktop`.

Start og hukommelse (slide 6). Ca. 1,6 s inkl. Docker-CLI på Windows, og 81–117 MiB pr. klon:

````
Measure-Command { docker run --rm --entrypoint dotnet ghcr.io/ahsm123/happy-headlines-article-api:11 --list-runtimes }
````

````
docker stats --no-stream --format "{{.Name}} {{.MemUsage}}" happy-headlines-article-api-1-1 happy-headlines-article-api-2-1
````

# Cleanup

````
docker compose -f compose.yaml up -d --build --no-deps --force-recreate article-api-1 article-api-2 article-api-3
````

Går tilbage til lokalt byggede kloner i Development.

# Hvis censor spørger: svar til de oplagte spørgsmål

- **Er en container ikke bare en lille VM?** Nej. En VM virtualiserer hardware og har sin egen kernel. En container er
  en almindelig Linux-proces, som kernen giver sit eget udsyn (namespaces) og sit eget budget (cgroups). Der er kun én
  kernel.
- **Hvorfor tag `:11` og ikke digest?** Et tag kan flyttes. Digest (`@sha256:dcdb78...`) kan ikke. I produktion ville jeg
  pinne digest. Det er en af forbedringerne på slide 14.
- **Er dev og prod så helt ens?** Kun det, der ligger i imaget: OS, runtime, biblioteker og kode. Konfiguration, data og
  netværk er stadig forskellige, og det skal de være. 12-factor kalder det "tools gap", og det er det, Docker lukker.
- **Hvorfor ikke køre databaserne i containers i produktion?** Det kan man, men state er det svære: backup, failover og
  diske. I dag har vi 12 Postgres-containers på én maskine, og det er fint til udvikling. I produktion ville jeg bruge en
  managed database eller et StatefulSet med persistente volumes.
- **Hvornår skal vi have Kubernetes?** Når vi har mere end én maskine. Compose kører på én host og kan ikke flytte
  containers, hvis maskinen dør. Det er en ny dependency med en reel driftsomkostning, så ikke før vi har brug for det.
- **Er containers usikre?** Isolationen er svagere end en VM's, fordi alle deler kernen. NIST 800-190 anbefaler fx at
  køre containers med samme følsomhed på samme host, og at bruge minimale base-images. Har man brug for stærkere
  isolation, kører man containers inde i VM'er, som cloud-udbyderne gør.
- **Hvad siger AoS?** Kap. 29 (Soaring in the Clouds) beskriver virtualisering som grundlaget for cloud: deling af
  hardware, betaling efter brug og skalering efter behov, og s. 468 gennemgår fordele og ulemper. Containers er samme
  idé et lag højere oppe. Tjek bogens formulering inden eksamen.
