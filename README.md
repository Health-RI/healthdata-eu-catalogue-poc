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

The containers run under Podman as [Quadlet](https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html)
units, managed by systemd: one file per container, network, volume and image build in `quadlet/`.

## Requirements

- Linux with systemd and **Podman 5.2 or later** (for example Fedora, RHEL/AlmaLinux 9.5+, Debian 13 or Ubuntu
  25.04+; Ubuntu 24.04 has Podman 4.9, which is too old). `install.sh` checks the version. On Windows or macOS, run
  it inside a Linux VM; this setup hasn't been tested in a Podman machine.
- **At least 12 GB** of memory for the containers.
- Around 50 GB of disk space. The first start compiles all Java services with Maven and takes 15 to 30 minutes.
- Internet access: Maven/npm downloads, container images, the EU acceptance validator and Drupal content, and Keycloak.
- A hosts entry: `127.0.0.1 healthdata-local.com` (in `/etc/hosts`).
- Rootless Podman may only publish ports from 1024 up, and the portal is on port 80. Allow it once:
  ```shell
  echo 'net.ipv4.ip_unprivileged_port_start=80' | sudo tee /etc/sysctl.d/90-unprivileged-port-80.conf
  sudo sysctl --system
  ```
- A clone path without spaces (systemd can't take one in a unit). `quadlet/install.sh` checks.

## Getting started

```shell
git clone --recurse-submodules https://github.com/Health-RI/healthdata-eu-catalogue-poc.git ~/healthdata-eu-catalogue-poc
cd ~/healthdata-eu-catalogue-poc
cp .env.example .env
quadlet/install.sh
systemctl --user start healthdata-eu-catalogue.target
```

`install.sh` copies the units to `~/.config/containers/systemd/healthdata-eu-catalogue/`, filling in this
repository's path, and reloads systemd, which turns each unit into a service. Run as root, it installs them
system-wide instead (then leave out `--user` below). The first start builds the images; follow it with
`journalctl --user -f` (`systemctl --user list-jobs` shows what is still starting). When it's done, open http://healthdata-local.com/. The central dispatcher may restart once
or twice at startup, until the reverse proxy serves the Domibus WSDL it reads; that's expected.

To start the stack at boot, without logging in: `systemctl --user enable healthdata-eu-catalogue.target` and
`loginctl enable-linger`.

## Day to day

| Task | Command |
|---|---|
| Start / stop everything | `systemctl --user start healthdata-eu-catalogue.target` / `stop` |
| Status | `systemctl --user list-dependencies healthdata-eu-catalogue.target` |
| Logs of a service | `journalctl --user -u hdeu-access -f` |
| Restart a service (after changing `.env` or its `config/`) | `systemctl --user restart hdeu-access` |
| Rebuild a service's image (after a submodule update) | `systemctl --user restart hdeu-access-build` (restarts the service with the new image too) |
| Rebuild all images | `systemctl --user restart '*-build.service'` |
| After changing a file in `quadlet/` | `quadlet/install.sh`, then restart the service (or its `-build` unit for a `.build` file) |
| Check the units | `quadlet/check.sh` (runs Podman's Quadlet generator, needs Podman or Docker) |
| Remove all data | stop everything, then `podman volume ls -q --filter name=healthdata-eu-catalogue-poc_ \| xargs -r podman volume rm` |
| Uninstall | stop everything, then `quadlet/install.sh --uninstall` (keeps images and volumes) |

Service names are the file names in `quadlet/` without the extension, for example `hdeu-hub-repo`, `mongodb` or
`reverse-proxy`. A container's name is its `ContainerName=`, for `podman logs`/`podman exec`. Installed as root,
leave out `--user` everywhere and use `sudo`.

An image is built once; restarting a service doesn't rebuild it, its `-build` unit does. Services only depend on
each other for start order (`Wants=`/`After=`, like compose's `depends_on`), so restarting one doesn't restart
others. The exceptions are the conditions compose had: hub-search needs a healthy OpenSearch, and the MongoDB nodes
need their keyfile.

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
   the starter kit's configuration of that release with `quadlet/` and `config/`. Run `quadlet/check.sh`: it also
   fails when a Dockerfile uses a new short base-image name, which then needs an alias in `quadlet/registries.conf`.
2. Rebuild all images, and remove the catalogue's data so it is recreated from the new configuration: see *Rebuild
   all images* and *Remove all data* above, then start everything again.
3. Commit the new submodule pointers, and update `source_commits` (and the module's `config/`) in the Azure
   deployment so the two stay the same.

## Notes

- `.env` is read by systemd (`EnvironmentFile=`): plain `KEY=value` lines. There are no defaults for empty values
  any more, so a `.env` made from an older `.env.example` needs `DRUPAL_URL`, `MAIL_SMTP_HOST` and `MAIL_SMTP_PORT`
  filled in (`install.sh` warns), and with `EMAIL_MODE=smtp` also `MAIL_SMTP_FROM`, which used to default to
  `MAIL_SMTP_USERNAME`. The portal's `VITE_*` URLs are set in `quadlet/hdeu-hub-ui.container`, no longer in `.env`.
- Moving from the earlier Docker Compose setup: Podman doesn't see Docker's volumes, so the catalogue starts empty.
- The bind-mounted configuration must be readable by the container users. Files checked out world-readable are; if
  yours aren't, `podman unshare chown -R 1001:1001 config/hub-repo` and
  `podman unshare chown -R 999:999 config/hub-search/conf`. Bind mounts are relabelled for SELinux (`:z`).
- hub-search logs `no such index [vocabulary_*]` once at startup. That's normal: vocabularies are only indexed in
  search when they are uploaded through hub-repo's API, and the portal doesn't use that index.
- The services' source is in the submodules. Report bugs upstream rather than changing it here.
