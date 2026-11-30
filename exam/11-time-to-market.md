# Oversigt

| Underspørgsmål                                   | Kør / vis                                      | Slide  |
|--------------------------------------------------|------------------------------------------------|--------|
| 1. Time to market og skaleringskuben             | Ingen demo                                     | 3 – 5  |
| 2. Mekanismer, der forbedrer time to market      | Demo: én service ændret → én pipeline          | 6 – 9  |
| 3. Arkitekturvalg, der gør time to market værre  | Demo fortsat: delt Contracts → seks pipelines  | 10 – 12 |

Filer til denne demo: `scripts/time-to-market.ps1`, `.github/workflows/*.yml`.

Kræver `gh` logget ind på GitHub (`gh auth status`). Intet skal startes i Docker.

Pointen i én sætning: **Y-aksen giver hurtig time to market, så længe services ikke deler kode, der tvinger dem til at
blive bygget og deployet sammen.**

# Demo 1: én service ændret (slide 8)

````
./scripts/time-to-market.ps1 164a7bb
````

Commit 164a7bb tilføjer en controller i ArticleApi og intet andet under `src/`.

Forventet:

````
Ændret  : ArticleApi

Pipeline              Tid  Status  Kode ændret?
Publish article image 86 s success ja

Pipelines kørt              : 1
Images uden egen ændring    : 0
````

Sig: ét team, én service, én pipeline, ét image på halvandet minut. Ingen andre teams blev involveret.

# Demo 2: hvorfor? `paths:` i workflowet (slide 8)

````
Get-Content .github/workflows/article-api.yml -TotalCount 14
````

Peg på `paths:`. ArticleApi-pipelinen starter kun, når ArticleApi, dens tests **eller den delte kode** ændres. Peg på
de to linjer `ServiceDefaults/**` og `Contracts/**`. Det er overgangen til demo 3.

# Demo 3: ét nyt event i Contracts (slide 9)

````
./scripts/time-to-market.ps1 2e1521c
````

Commit 2e1521c tilføjer `NewSubscriptionEvent`. Det er kun SubscriberApi og NewsletterApi, der bruger det.

Forventet:

````
Ændret  : Contracts, NewsletterApi, SubscriberApi

Pipeline                 Tid  Status  Kode ændret?
Publish article image    51 s success NEJ - kun delt kode
Publish comment image    43 s success NEJ - kun delt kode
Publish draft image      46 s success NEJ - kun delt kode
Publish newsletter image 44 s success ja
Publish profanity image  39 s success NEJ - kun delt kode
Publish publisher image  69 s success NEJ - kun delt kode

Pipelines kørt              : 6
Images uden egen ændring    : 5
Årsag                       : delt projekt (Contracts) er i paths: i alle workflows
````

Sig: ét event til to services gav seks pipelines og fem nye images af services, der ikke var ændret. Det gik stadig
hurtigt (ca. 1 min), fordi pipelinen er automatisk. Men i produktion ville fem teams skulle stole på, at et nyt image af
deres service er uskadeligt, eller teste og deploye det. Det er koordinering, og koordinering er det, der æder time to
market.

SubscriberApi står ikke i listen, fordi dens pipeline først blev tilføjet senere samme dag (commit ba3c025).

# Hvis `gh` fejler under eksamen

Tallene ovenfor er målt 30/11 og står på slide 8 og 9. Vis slides i stedet og kør
`Get-Content .github/workflows/article-api.yml -TotalCount 14` lokalt.
