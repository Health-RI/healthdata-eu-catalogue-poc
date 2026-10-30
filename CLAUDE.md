# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

Health-RI's local proof of concept of the HealthData@EU Central Platform, as a candidate replacement for CKAN +
Discovery Service. It holds **configuration only**. Every service is built from a git submodule under `services/`
(HealthData@EU repos on code.europa.eu, pinned to Release 8). **Don't edit submodule code**: changes there can't be
pushed upstream from here and are lost on the next submodule update. Fix things in `docker-compose.yml`, `config/` or `.env`.

Adapted from `hdeu-starter-kit` Release 8 (see `NOTICE.md`). The main differences: one compose project instead of five,
no Keycloak container (external Keycloak via `.env`, see `keycloak/README.md`), and compose profiles.

## Commands

- `docker compose up --build -d [service]` starts or rebuilds; `docker compose down` stops.
- Profiles: `COMPOSE_PROFILES` in `.env`. `exchange` = Domibus + central/national dispatchers; `cms` = Drupal.
- `down -v` also wipes the Domibus MySQL volumes, which hold the uploaded PModes and plugin users (`scripts/domibus-setup.sh` restores them).
- Updating a service: `git -C services/<repo> checkout <commit>`, rebuild, and commit the new submodule pointer.
- There is no test runner. Test through the Postman collections in `postman/` and the README's walkthroughs.

## Things that span several files

- **Routing**: `config/nginx/nginx.conf` maps `healthdata-local.com` paths to services (`/`, `/hub/api/{repo,search,store}/`,
  `/healthData/`, `/auth/`, `/api/virtuoso/`, `/catalogue-statistics/api/`). There is no `/keycloak/` route.
- **EU exchange**: national-dispatcher-1 → domibus-national ⇒ AS4 ⇒ domibus-europe → health-data-dispatcher → hdeu-hub-repo.
  The Domibus `container_name`s are the hostnames in `config/domibus/pmode-current-*.xml` and in the dispatchers'
  `WSDL_LOCATION`; rename them together. The party IDs `europe_ap`/`greece_ap` must match the PModes, the dispatcher env vars and
  the keystores. They are the starter kit's test parties.
- **Shared API keys** are hard-coded per service and must match pairwise (e.g. `HUB_REPO_API_KEY` = `HUB_REPO_X_API_KEY`,
  `DISPATCHER_X_API_KEY` = `HEALTH_DATA_DISPATCHER_API_KEY`, `PIVEAU_STORE_API_KEY`). Change every copy.
- **Coupled limits**: the hub-repo and hub-search body limits (64 MB) are sized with their 3g heaps and OpenSearch's 100 MB limit;
  hdeu-access's 32 MB body / 15 MB storage limits follow from MongoDB's 16 MB BSON limit. Read the compose comments first.
- **Keycloak**: `hdeu-auth` hard-codes client ID `eu-login-client`; roles are the realm roles `data-user`/`data-admin`/`hdab-user`.
  `hdeu-access` won't start while the JWKS URL derived from `KEYCLOAK_URL`/`KEYCLOAK_REALM` is unreachable.
