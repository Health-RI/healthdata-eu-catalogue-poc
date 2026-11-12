# HealthData@EU catalogue: Health-RI proof of concept

A local setup of the [HealthData@EU](https://code.europa.eu/healthdataeu) Central Platform, which Health-RI is
evaluating as the replacement for its CKAN + Discovery Service dataset catalogue. It contains:

- **the catalogue**: hub-repo (DCAT/HealthDCAT-AP store, Virtuoso), hub-search (OpenSearch), the portal UI, file
  store, translation, statistics, data access applications and mail;
- **the central dispatcher**, without Domibus: the portal needs its catalogue-mapping API to create, list and delete
  catalogues. Sending to the EU isn't set up (no Domibus), so its schedulers are off.

Its components and configuration match Health-RI's Azure deployment (module `healthdata-eu-catalogue` in
[healthri-infra-as-code](https://github.com/Health-RI/healthri-infra-as-code)). The differences are platform ones:
local MongoDB and PostgreSQL containers instead of Azure's managed databases, the starter kit's fixed API keys
instead of generated ones, plain HTTP, and the services' ports published for the Postman collections. The portal's
editorial pages come from the EU acceptance Drupal.

This repository holds configuration only. Each service is built from a git submodule under `services/`, pinned to
HealthData@EU **Release 8**. The setup is adapted from the HealthData@EU starter kit (see [NOTICE.md](NOTICE.md)).
Keycloak is not included: login uses an external Keycloak, see [keycloak/README.md](keycloak/README.md).

## Requirements

- Docker with Compose v2.20 or later; give Docker **at least 12 GB** of memory
  (Windows/WSL 2: `memory` in `%UserProfile%\.wslconfig`).
- Around 50 GB of disk space. The first build compiles all Java services with Maven and takes 15 to 30 minutes.
- Internet access: Maven/npm downloads, Docker images, the EU acceptance validator and Drupal content, and Keycloak.
- A hosts entry: `127.0.0.1 healthdata-local.com`
  (Windows: `C:\Windows\System32\drivers\etc\hosts`, edited as administrator).

## Getting started

On Windows, clone into a short path such as `C:\dev\`. Some submodule clones fail with `'$GIT_DIR' too big` when
the parent folder is deeply nested; `git submodule update --init` in a shorter location fixes it.

```shell
git clone --recurse-submodules https://github.com/Health-RI/healthdata-eu-catalogue-poc.git
cd healthdata-eu-catalogue-poc
cp .env.example .env
docker compose up --build -d
```

Open http://healthdata-local.com/. The central dispatcher may restart once or twice at startup, until the reverse
proxy serves the Domibus WSDL it reads; that's expected.

## Where to find things

| What | URL | Credentials |
|---|---|---|
| Portal | http://healthdata-local.com/ | Keycloak user (see below) |
| Datasets / catalogues | http://healthdata-local.com/healthdata-central-platform/datasets, `.../catalogues` | none |
| Catalogue management | http://healthdata-local.com/healthdata-central-platform/administration/catalogues | user with `data-admin` |
| hub-repo API (write) | http://localhost:9080 | header `x-api-key: 7c6a7c98-20e1-4915-ba0c-985b6724560b` |
| hub-search API | http://healthdata-local.com/hub/api/search/search | none |
| SPARQL | http://healthdata-local.com/api/virtuoso/sparql, http://localhost:8890/sparql | `dba` / `dba` (Conductor: http://localhost:8890/conductor) |
| Central dispatcher API | http://localhost:5102 | header `X-API-KEY: 47173bdf-bba8-436c-912c-ad12be97ba34` |
| PostgreSQL | `localhost:5442`, databases `statistics_db`, `translations_db` | `db_user` / `wqwdqwefsdaw34%` |
| MongoDB | `mongodb://mongoAdmin:mongoSecret123!@localhost:27017/?authSource=admin&directConnection=true` | |

These are the starter kit's local defaults. Don't reuse them outside a laptop.

## Login (Keycloak)

The portal logs in through `hdeu-auth` against the Keycloak configured in `.env` (`KEYCLOAK_URL`, `KEYCLOAK_REALM`,
`KEYCLOAK_CLIENT_SECRET`). Until a realm with the `eu-login-client` client and the `data-user`/`data-admin`/`hdab-user`
roles exists, **login fails**, but everything that doesn't need a login works: browsing, search and the APIs.
Setup: [keycloak/README.md](keycloak/README.md).

## Loading datasets into the catalogue

Directly into hub-repo, with the `postman/HealthData Hdeu-Hub-Repo Starter Kit` collection:
1. **Create/Update Catalogue** creates catalogue `e844e83e-a88f-47dd-a362-bf102d001096`.
2. **Create Dataset** adds a HealthDCAT-AP dataset (Turtle) to it.

See [HOW_TO_handle_catalogues_and_datasets.md](HOW_TO_handle_catalogues_and_datasets.md) for update and delete.

## Updating to a new release

1. Check out the new release in each submodule (`git -C services/<repo> checkout <tag-or-commit>`) and compare
   the starter kit's configuration of that release with `compose.yaml` and `config/`.
2. Remove the catalogue's data so it is recreated from the new configuration:
   ```shell
   docker compose down -v
   docker compose up --build -d
   ```
3. Commit the new submodule pointers, and update `source_commits` (and the module's `config/`) in the Azure
   deployment so the two stay the same.

## Notes

- On Linux, the bind-mounted configuration must be readable by the container users:
  `sudo chown -R 1001:1001 config/hub-repo` and `sudo chown -R 999:999 config/hub-search/conf`.
- hub-search logs `no such index [vocabulary_*]` once at startup. That's normal: vocabularies are only indexed in
  search when they are uploaded through hub-repo's API, and the portal doesn't use that index.
- The services' source is in the submodules. Report bugs upstream rather than changing it here.
