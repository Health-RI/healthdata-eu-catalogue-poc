# HealthData@EU catalogue: Health-RI proof of concept

A local setup of the [HealthData@EU](https://code.europa.eu/healthdataeu) Central Platform, which Health-RI is
evaluating as the replacement for its CKAN + Discovery Service dataset catalogue. It contains:

- **the catalogue**: hub-repo (DCAT/HealthDCAT-AP store, Virtuoso), hub-search (OpenSearch), the portal UI, file
  store, translation, statistics, metadata quality assessment (MQA), data access applications and mail;
- **the EU exchange** (profile `exchange`): a local simulation of sending datasets to the EU through eDelivery,
  with a national and a Europe Domibus access point and the national and central dispatchers;
- **Drupal** (profile `cms`) for the portal's editorial pages.

This repository holds configuration only. Each service is built from a git submodule under `services/`, pinned to
HealthData@EU **Release 9**. The setup is adapted from the HealthData@EU starter kit (see [NOTICE.md](NOTICE.md)).
Keycloak is not included: login uses an external Keycloak, see [keycloak/README.md](keycloak/README.md).

## Requirements

- Docker with Compose v2.20 or later; give Docker **at least 12 GB** of memory, 16 GB if everything runs
  (Windows/WSL 2: `memory` in `%UserProfile%\.wslconfig`). Measured: about 9 to 10 GB in use with all profiles running.
- Around 50 GB of disk space. The first build compiles all Java services with Maven and takes 15 to 30 minutes.
- Internet access: Maven/npm downloads, Docker images, the EU acceptance validator and Drupal content, and Keycloak.
- A hosts entry: `127.0.0.1 healthdata-local.com`
  (Windows: `C:\Windows\System32\drivers\etc\hosts`, edited as administrator).

## Getting started

On Windows, clone into a short path such as `C:\dev\`. Some submodule clones fail with `'$GIT_DIR' too big` when
the parent folder is deeply nested; `git submodule update --init` in a shorter location fixes it.

```shell
# Windows only, before cloning: hdeu-cms has paths longer than 260 characters
git config --global core.longpaths true

git clone --recurse-submodules https://github.com/Health-RI/healthdata-eu-catalogue-poc.git
cd healthdata-eu-catalogue-poc
cp .env.example .env
docker compose up --build -d
```

Then, only once (the result is kept in the Domibus database volumes):

```shell
sh scripts/domibus-setup.sh   # uploads the PModes and creates the dispatchers' plugin users
```

Open http://healthdata-local.com/. Domibus needs 3 to 4 minutes to start; until then the two dispatchers restart a
few times, which is expected.

### Profiles

`COMPOSE_PROFILES` in `.env` selects the optional parts: `exchange` (Domibus + dispatchers) and `cms` (Drupal).
Both are on by default. Set `COMPOSE_PROFILES=` to run only the catalogue.

## Where to find things

| What | URL | Credentials |
|---|---|---|
| Portal | http://healthdata-local.com/ | Keycloak user (see below) |
| Datasets / catalogues | http://healthdata-local.com/healthdata-central-platform/datasets, `.../catalogues` | none |
| Catalogue management | http://healthdata-local.com/healthdata-central-platform/administration/catalogues | user with `data-admin` |
| hub-repo API (write) | http://localhost:9080 | header `x-api-key: 7c6a7c98-20e1-4915-ba0c-985b6724560b` |
| hub-search API | http://healthdata-local.com/hub/api/search/search | none |
| MQA read API | http://healthdata-local.com/mqa/api/ (e.g. `datasets/{id}`, `catalogues`, `global`, `methodology`) | none |
| MQA evaluator | http://localhost:8096 (`POST /evaluations?testUrls=true` with one dataset as RDF) | none |
| SPARQL | http://localhost:8890/sparql | `dba` / `dba` |
| Central dispatcher API | http://localhost:5102 | header `X-API-KEY: 47173bdf-bba8-436c-912c-ad12be97ba34` |
| National dispatcher API | http://localhost:6100/national-dispatcher | header `X-API-Key: c0107b96-78a1-408e-b05f-a65eb3a3d0a8` |
| Domibus Europe / national | http://localhost:18080/domibus, http://localhost:28080/domibus | `admin` / `123456` |
| Drupal | http://localhost:8088/user | `admin` / `admin` |
| pgAdmin | http://localhost:7080 | `pgadmin@eurodyn.com` / `1qaz#WSX` |
| MongoDB | `mongodb://mongoAdmin:mongoSecret123!@localhost:27017/?authSource=admin&directConnection=true` | |
| OpenSearch Dashboards | http://localhost:5601 | none |
| MailHog | http://localhost:8025 | none |

These are the starter kit's local defaults. Don't reuse them outside a laptop.

## Login (Keycloak)

The portal logs in through `hdeu-auth` against the Keycloak configured in `.env` (`KEYCLOAK_URL`, `KEYCLOAK_REALM`,
`KEYCLOAK_CLIENT_SECRET`). Until a realm with the `eu-login-client` client and the `data-user`/`data-admin`/`hdab-user`
roles exists, **login fails**, but everything that doesn't need a login works: browsing, search, the APIs and the
EU exchange. Setup: [keycloak/README.md](keycloak/README.md).

## Loading datasets into the catalogue

Directly into hub-repo, with the `postman/HealthData Hdeu-Hub-Repo Starter Kit` collection:
1. **Create/Update Catalogue** creates catalogue `e844e83e-a88f-47dd-a362-bf102d001096`.
2. **Create Dataset** adds a HealthDCAT-AP dataset (Turtle) to it.

See [HOW_TO_handle_catalogues_and_datasets.md](HOW_TO_handle_catalogues_and_datasets.md) for update and delete.

## Sending a dataset to the EU (local simulation)

```
national-dispatcher-1 → domibus-national ══AS4══► domibus-europe → health-data-dispatcher → hdeu-hub-repo
      (national side)      (greece_ap)               (europe_ap)          (EU side)            (EU catalogue)
```

1. Run `scripts/domibus-setup.sh` once, if you haven't yet. Optionally check the link in either Domibus UI:
   **Connection Monitoring → Send**.
2. On the EU side, the catalogue must exist and be mapped to the sending party:
   - hub-repo collection: **Create/Update Catalogue**;
   - `postman/HealthData Central-Dispatcher Starter Kit` collection: **Create Catalog Mapping (GR)**, which maps
     the catalogue to `greece_ap`. Creating the catalogue in the portal's catalogue management does both at once.
3. Send the dataset with `postman/HealthData Connected Entity Dispatcher Starter Kit`, **Dataset → Create Dataset**
   (`POST /national-dispatcher/datasets`). The answer has `validationStatus: PENDING`.
4. Follow it with **Track Outgoing Message → Track Outgoing Messages**. It goes from `validationStatus: SUCCESS`
   (checked against the EU validator) to `domibusStatus: ACKNOWLEDGED`. After 1 to 2 minutes the dataset is in the
   catalogue and in search; a verification report is sent back to the national dispatcher.

`europe_ap`, `greece_ap` and their certificates are the starter kit's **test** parties. Sending to the real EU needs
onboarding with the European Commission (Health-RI's own party ID, certificates and the EC's PMode), and then only
the national side (`domibus-national`, `national-dispatcher-1`) runs here.

## Metadata quality (MQA)

Since Release 9 the Central Platform scores the metadata quality of every dataset against the HealthDCAT-AP
Metadata Quality Assessment methodology ([config/hdeu-mqa/methodology-1.0.yaml](config/hdeu-mqa/methodology-1.0.yaml)).
hdeu-hub-repo notifies `hdeu-mqa-core` of every dataset change (`HDEU_MQA_CONFIG` in
[config/hub-repo/conf/config.json](config/hub-repo/conf/config.json)); core has the dataset scored by
`hdeu-mqa-evaluator`, keeps the results in MongoDB (database `mqa`), writes the score back so hub-search can filter
on it, and sends a quality report to the national dispatcher through the central dispatcher. A nightly run assesses
any dataset it missed. Without the `exchange` profile, set `HDEU_MQA_REPORTS_ENABLED=false` in `.env`.
The evaluator tests the URLs in each dataset, so it needs outbound internet access.

## Drupal

Drupal serves the portal's home, documentation, glossary and newsletter pages. By default the portal loads them from
the EU acceptance Drupal, which has the premade content. To use the local Drupal, set `DRUPAL_URL=http://localhost:8088/`
in `.env` and run `docker compose up -d hdeu-hub-ui`. After changing Drupal code: `docker compose exec drupal drush cr`.

## Updating to a new release

1. Check out the new release in each submodule (`git -C services/<repo> checkout <tag-or-commit>`) and compare
   the starter kit's configuration of that release with `compose.yaml` and `config/`.
2. Remove the catalogue's data so it is recreated from the new configuration. Keep the Domibus volumes, or run
   `scripts/domibus-setup.sh` again afterwards:
   ```shell
   docker compose down
   docker volume ls -q --filter name=healthdata-eu-catalogue-poc | grep -v domibus | xargs docker volume rm
   docker compose up --build -d
   ```
3. Commit the new submodule pointers.

## Notes

- On Linux, the bind-mounted configuration must be readable by the container users:
  `sudo chown -R 1001:1001 config/hub-repo`, `sudo chown -R 999:999 config/hub-search/conf` and
  `sudo chown -R 1000:1000 config/hdeu-mqa`.
- hub-search logs `no such index [vocabulary_*]` once at startup. That's normal: vocabularies are only indexed in
  search when they are uploaded through hub-repo's API, and the portal doesn't use that index.
- The services' source is in the submodules. Report bugs upstream rather than changing it here.
