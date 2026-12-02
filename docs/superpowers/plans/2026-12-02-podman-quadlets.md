# Podman Quadlet Migration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace `compose.yaml` with Podman Quadlet units that run the same 19 containers with the same images,
configuration, networks, volumes, ports and start order, managed by systemd.

**Architecture:** One Quadlet file per compose object under `quadlet/`: `.network` (13), `.volume` (8), `.build` (11,
one per locally built image) and `.container` (19). A plain systemd target, `healthdata-eu-catalogue.target`, groups
them so the stack starts and stops with one command. Quadlet needs absolute paths for build contexts, bind mounts and
the `[Service] EnvironmentFile=`, so `quadlet/install.sh` renders the units, replacing `@REPO_DIR@` with the repository's
absolute path, into the Quadlet search path and reloads systemd. `quadlet/check.sh` runs Podman's own generator
(`quadlet -dryrun`) over the rendered units: that is the test.

**Tech Stack:** Podman >= 5.2 (`.build` units; `Notify=healthy` and `NetworkAlias=` need 5.0), systemd, POSIX sh.

**Spec:** the goal as the user gave it ("migrate compose.yaml to podman quadlets"), plus `compose.yaml` at 1345f65 as
the behavioural reference: everything it configures must have an equivalent here.

## Global Constraints

- Configuration only: no edits under `services/` (CLAUDE.md).
- Same container names as compose (`container_name`); other containers resolve them by DNS (`health-data-dispatcher`, `virtuoso`, …).
- Same published host ports, same environment values, same bind mounts, same images and tags.
- Image references fully qualified (`docker.io/...`); Podman refuses or prompts for short names.
- Network and volume names keep compose's `<project>_<name>` form: `healthdata-eu-catalogue-poc_<name>`.
- Literal `%` in a unit is written `%%` (systemd specifier); `${VAR}` is expanded by systemd from `.env`.
- systemd has no `${VAR:-default}`: defaults move into `.env.example`, or into the unit when they are not user settings.
- Files used inside Linux containers keep LF endings (`.gitattributes`).

## Review Focus

1. Builds take 15–30 minutes: a `.build` unit under systemd's default 90 s start timeout is killed mid-build → `TimeoutStartSec` on build and container units.
2. `restart: on-failure` services (hdeu-access, hdeu-dispatcher) exit quickly at startup; systemd's default 100 ms restart delay trips the start-rate limit (5 in 10 s) and gives up → `RestartSec=10`.
3. The postgres password `wqwdqwefsdaw34%` has a `%`: unescaped, systemd rejects the unit → `%%`, verified by `check.sh` output.
4. nginx resolves every upstream at startup and exits on an unknown host; compose got away with it by timing → reverse-proxy `After=`/`Wants=` all eight upstreams, plus `Restart=on-failure`.
5. Rootless Podman can't bind port 80 or raise `memlock` to unlimited → README documents `net.ipv4.ip_unprivileged_port_start=80`; OpenSearch gets `bootstrap.memory_lock=false` (single-node mode skips the bootstrap check, so the compose setting only ever produced a warning when mlock failed).

---

### Task 1: Networks, volumes and the target

**Files:**
- Create: `quadlet/<name>.network` for each of the 13 compose networks (`elastic-nw`, `mongo-nw`, `virtuoso-repo-nw`, `search-repo-nw`, `data-upload-repo-nw`, `ui-search-nw`, `ui-repo-nw`, `ui-virtuoso-nw`, `ui-data-upload-nw`, `statistic-db-nw`, `search-statistic-nw`, `statistics-ui-nw`, `proxy-ui-nw`), each `[Network] NetworkName=healthdata-eu-catalogue-poc_<name>`.
- Create: `quadlet/<name>.volume` for the 8 volumes, `[Volume] VolumeName=healthdata-eu-catalogue-poc_<name>`.
- Create: `quadlet/healthdata-eu-catalogue.target` (`[Install] WantedBy=default.target`).
- Modify: `.gitattributes` — LF for `*.container *.network *.volume *.build *.target`.

**Interfaces:** Produces unit names `<name>.network` / `<name>.volume` that containers reference.

- [ ] Write the files; commit with Task 4 once `check.sh` exists.

### Task 2: Image builds

**Files:** Create `quadlet/<container>.build` for reverse-proxy (`config/nginx`), hdeu-hub-repo, hdeu-hub-translation,
hdeu-hub-ui, hdeu-hub-search, hdeu-hub-store, hdeu-access, hdeu-mail (`services/hdeu-email`), hdeu-auth,
hdeu-hub-statistics, hdeu-dispatcher.

- `[Build] ImageTag=localhost/<compose image name>:latest`, `SetWorkingDirectory=@REPO_DIR@/<context>`.
- `[Service] TimeoutStartSec=3600`.

**Interfaces:** `Image=<container>.build` in Task 3.

### Task 3: Containers

**Files:**
- Create: `quadlet/<service>.container` for all 19 compose services.
- Create: `config/mongo/rs-init.sh`, `config/mongo/rs-init.js` (mongo-init's inline script, unchanged logic), mounted read-only into mongo-init.

Mapping rules, compose → Quadlet:

| compose | Quadlet |
|---|---|
| `container_name` | `ContainerName=` |
| `image` + `build` | `Image=<name>.build` |
| `image` (pulled) | `Image=docker.io/...` |
| `ports` | `PublishPort=` |
| `environment` | `Environment=` (quoted if it has spaces); `${VAR}` from `[Service] EnvironmentFile=@REPO_DIR@/.env` |
| bind mount | `Volume=@REPO_DIR@/...:...:z` (plus `ro` where compose had it) |
| named volume | `Volume=<name>.volume:...` |
| `networks` | one `Network=<name>.network` each; alias → `NetworkAlias=` (reverse-proxy is on one network only) |
| `depends_on` | `[Unit] Requires=` + `After=` |
| `condition: service_healthy` | dependency has `HealthCmd=…` + `Notify=healthy` |
| `condition: service_completed_successfully` | dependency is `[Service] Type=oneshot RemainAfterExit=yes` |
| `command` | `Exec=` |
| `restart: on-failure/always` | `[Service] Restart=…` `RestartSec=10` |
| `logging.max-size` | dropped: journald (Podman's default under systemd) rotates |
| `ulimits.memlock` | dropped, see Review Focus 5 |

Every container: `[Unit] PartOf=healthdata-eu-catalogue.target`, `[Service] TimeoutStartSec=900` (image pull),
`[Install] WantedBy=healthdata-eu-catalogue.target`. Units without `${VAR}` don't get the `EnvironmentFile=`.

`.env` keys referenced by units: `HEALTHDATA_SERVER_NAME`, `HEALTHDATA_ACCESS_COOKIE_SECURE`, `HEALTHDATA_COOKIES_DOMAIN`,
`KEYCLOAK_URL`, `KEYCLOAK_REALM`, `KEYCLOAK_CLIENT_SECRET`, `KEYCLOAK_ADMIN_USERNAME`, `KEYCLOAK_ADMIN_PASSWORD`,
`EU_LOGIN_SERVER_ADDRESS`, `DRUPAL_URL`, `EMAIL_MODE`, `MAIL_*`, `EMAIL_NOTIFICATION_GROUP`. The `VITE_*` overrides
compose allowed are not in `.env.example`; their defaults go into the unit literally.

**Interfaces:** Consumes Tasks 1–2 unit names. Produces `<service>.service` units.

### Task 4: install.sh, check.sh

**Files:** Create `quadlet/install.sh`, `quadlet/check.sh`.

- `install.sh [target-dir]`: refuse a repo path containing whitespace (systemd paths); refuse if `.env` is missing; render
  `quadlet/*.{network,volume,build,container}` with `sed "s|@REPO_DIR@|$repo|g"` into
  `${XDG_CONFIG_HOME:-$HOME/.config}/containers/systemd/healthdata-eu-catalogue/` (root: `/etc/containers/systemd/healthdata-eu-catalogue/`),
  removing stale units there first; copy the `.target` to `~/.config/systemd/user/` (root: `/etc/systemd/system/`);
  `systemctl [--user] daemon-reload`.
- `check.sh`: render into a temp dir and run `/usr/libexec/podman/quadlet -dryrun` (rootful layout) — locally if present,
  otherwise in `quay.io/podman/stable` via podman or docker. Fails if the generator prints an error/warning or if it
  produced fewer than 19 container + 11 build + 13 network + 8 volume services.

- [ ] **Test:** `sh quadlet/check.sh` → `OK: 51 units generated`.
- [ ] **Test:** grep the dry-run output: `--env DB_PASSWORD=wqwdqwefsdaw34%%`, `--network-alias healthdata-local.com`, `--sdnotify=healthy` on opensearch, `TimeoutStartSec=3600` on every `-build.service`.
- [ ] **Runtime smoke test** (systemd + Podman in a privileged Fedora container): start mongodb, mongodb-secondary, mongo-init, opensearch, statistic-db, virtuoso; expect all `active`, mongo-init logs `Replica set rs0 is ready.`, opensearch active only after healthy, `podman exec statistic-db psql …` works with the `%` password, the `${KEYCLOAK_URL}` expansion visible in `podman inspect hdeu-...`-style test on one built unit (reverse-proxy build).
- [ ] Commit.

### Task 5: Remove compose, update docs

**Files:** Delete `compose.yaml`. Modify `README.md` (requirements, getting started, update-a-release, notes), `CLAUDE.md`
(commands, routing/config notes that name `compose.yaml`), `NOTICE.md` (file list), `.env.example` (`DRUPAL_URL`,
`MAIL_SMTP_HOST`, `MAIL_SMTP_PORT` explicit — no `:-` defaults any more).

- [ ] Docs describe: Podman >= 5.2 on Linux with systemd (Windows/macOS: inside a Podman machine, untested here),
  `sysctl net.ipv4.ip_unprivileged_port_start=80`, `loginctl enable-linger` for start at boot, install / start / stop /
  logs / rebuild a service / reset data commands.
- [ ] `grep -rn "docker compose\|compose.yaml" --exclude-dir=services --exclude-dir=docs .` → no stale hits.
- [ ] Commit.

### Task 6: Review and PR

- [ ] Three independent reviewers (correctness vs compose; Quadlet/systemd best practices; docs/operability).
- [ ] Judge each finding (superpowers:receiving-code-review), apply the worthwhile ones, re-run `check.sh`.
- [ ] Push branch, open PR against `main`.
