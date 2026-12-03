# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

Health-RI's local proof of concept of the HealthData@EU Central Platform, as a candidate replacement for CKAN +
Discovery Service. It holds **configuration only**. Every service is built from a git submodule under `services/`
(HealthData@EU repos on code.europa.eu, pinned to Release 8). **Don't edit submodule code**: changes there can't be
pushed upstream from here and are lost on the next submodule update. Fix things in `quadlet/`, `config/` or `.env`.

Adapted from `hdeu-starter-kit` Release 8 (see `NOTICE.md`). Its components and configuration mirror the Azure
deployment, module `modules/healthdata-eu-catalogue` in Health-RI/healthri-infra-as-code: the catalogue plus the central
dispatcher without Domibus; no EU exchange (Domibus, national dispatcher), no Drupal, no Keycloak container (external
Keycloak via `.env`). Keep the two in step: a change to a service's configuration here usually belongs there too.

## Commands

- The stack runs as Podman Quadlet units (`quadlet/`: one `.container`/`.network`/`.volume`/`.build` per object).
  `quadlet/install.sh` renders them (`@REPO_DIR@` -> absolute repo path) into `~/.config/containers/systemd/` and
  reloads systemd; rerun it after editing a unit.
- `systemctl --user start|stop healthdata-eu-catalogue.target`; one service: `systemctl --user restart <unit name>`.
  Images are built once (`.build` units have `RemainAfterExit=yes`); rebuild with `systemctl --user restart <unit name>-build`.
  Logs: `journalctl --user -u <unit name>`.
- Updating a service: `git -C services/<repo> checkout <commit>`, restart its `-build` unit, and commit the new submodule pointer.
- `quadlet/check.sh` validates the units with Podman's Quadlet generator (needs Podman or Docker), and that every
  base image in the Dockerfiles has a short-name alias in `quadlet/registries.conf`. Otherwise there is no test
  runner: test through the Postman collections in `postman/` and the README's walkthroughs.

## Things that span several files

- **Routing**: `config/nginx/nginx.conf` maps `healthdata-local.com` paths to services (`/`, `/hub/api/{repo,search,store}/`,
  `/healthData/`, `/auth/`, `/api/virtuoso/sparql`, `/catalogue-statistics/api/`), the same as the Azure proxy. There is no `/keycloak/` route.
- **Central dispatcher without Domibus**: hdeu-access needs `health-data-dispatcher`'s catalogue-mapping API to create/list/delete
  catalogues. The dispatcher won't start without a Domibus WSDL, so `WSDL_LOCATION` points at the proxy's
  `/domibus/services/wsplugin`, which serves the WSDL from the dispatcher's own submodule. All its schedulers are off.
- **Unit syntax**: `${VAR}` in `Environment=` is filled in by systemd from `.env` (`[Service] EnvironmentFile=`), with
  no `${VAR:-default}`; a literal `%` must be written `%%` (the postgres password). Images are fully qualified
  (`docker.io/...`); the Dockerfiles' short names resolve through `quadlet/registries.conf`. compose's plain
  `depends_on` is `Wants=`+`After=`; `Requires=` only where compose had a condition (healthy OpenSearch, Mongo keyfile).
  `check.sh` allow-lists the `[Unit]`/`[Service]`/`[Install]` keys, which systemd would otherwise not check.
- **Config files vs env vars**: hub-repo and hub-translation read their settings (keys, triplestore, database) from the mounted
  `config/hub-*/conf/*.json`; hub-repo's file outranks environment variables. hub-store reads `MONGO_DB_NAME`, not `MONGO_DB`.
- **Shared API keys** are hard-coded per service and must match pairwise (e.g. `HUB_REPO_API_KEY` = `HUB_REPO_X_API_KEY`,
  `DISPATCHER_X_API_KEY` = `HEALTH_DATA_DISPATCHER_API_KEY`, `PIVEAU_STORE_API_KEY`). Change every copy.
- **Coupled limits**: the hub-repo and hub-search body limits (64 MB) are sized with their 3g heaps and OpenSearch's 100 MB limit;
  hdeu-access's 32 MB body / 15 MB storage limits follow from MongoDB's 16 MB BSON limit. Read the comments in the `.container` files first.
- **Keycloak**: `hdeu-auth` hard-codes client ID `eu-login-client`; roles are the realm roles `data-user`/`data-admin`/`hdab-user`.
  `hdeu-access` won't start while the JWKS URL derived from `KEYCLOAK_URL`/`KEYCLOAK_REALM` is unreachable.
