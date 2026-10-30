# Keycloak setup

This repository does not run Keycloak. The portal logs in through `hdeu-auth` against an external Keycloak
(Health-RI's test instance by default), configured in `.env`:

| Variable | Meaning |
|---|---|
| `KEYCLOAK_URL` | Base URL, e.g. `https://keycloak-test.healthdata.nl` (no `/realms/...`) |
| `KEYCLOAK_REALM` | Realm that holds the client and roles below |
| `KEYCLOAK_CLIENT_SECRET` | Secret of the `eu-login-client` client |
| `KEYCLOAK_ADMIN_USERNAME` / `KEYCLOAK_ADMIN_PASSWORD` | Optional, see [Admin account](#admin-account-optional) |

Until the realm is set up, `.env.example` points at the existing `health-ri` realm. The stack starts, because
`hdeu-access` only needs the realm's public keys (JWKS) at startup, but **login fails** because that realm has no
`eu-login-client` client yet.

## What the realm needs

These names are fixed in the HealthData@EU code and cannot be changed through configuration:

- **Client `eu-login-client`**: confidential (client authentication on), standard flow (authorization code) enabled.
  `hdeu-auth` hard-codes this client ID in its login callback.
  - Valid redirect URI: `http://healthdata-local.com/auth/api/callback`
  - Web origin: `http://healthdata-local.com`
  - Valid post logout redirect URI: `http://healthdata-local.com/*`
- **Realm roles** `data-user`, `data-admin` and `hdab-user`. `hdeu-auth` and `hdeu-access` read them from the
  `realm_access.roles` claim of the access token, so they must be realm roles, not client roles.
  - `data-user`: regular portal user (datasets, applications)
  - `data-admin`: admin panel, including catalogue management
  - `hdab-user`: Health Data Access Body user
- **Groups** (optional but convenient): `data-user-grp`, `hdab-user-grp` and `admin-user-grp`, each granting the matching role.

The token-exchange feature that the starter kit enables is only used for EU Login, which this setup does not use
(`IS_DEV_MODE=true`).

## Option A: dedicated realm (recommended for the proof of concept)

Import [`realm-healthdata.json`](realm-healthdata.json) as a new realm. In the admin console, open the realm
dropdown, choose **Create realm** and upload the file. It contains the client, roles and groups above, with
`data-user-grp` as the default group. It has no users, no identity providers and no client secret; Keycloak
generates a new secret and new signing keys on import.

Then:
1. **Clients → eu-login-client → Credentials**: copy the secret into `KEYCLOAK_CLIENT_SECRET`.
2. Set `KEYCLOAK_REALM=healthdata` in `.env`.
3. Create test users under **Users**, or link the realm to `health-ri` as an identity provider so existing
   Health-RI accounts can log in. New users join `data-user-grp` automatically; add them to `admin-user-grp`
   for the admin panel.
4. `docker compose up -d hdeu-auth hdeu-access` to apply the new settings.

## Option B: inside the shared `health-ri` realm

Create the client, the three realm roles and the groups by hand, or with a partial import of the same JSON
(**Realm settings → Action → Partial import**, selecting only clients, realm roles and groups). In
`healthri-infra-as-code` this belongs in `modules/keycloak-realm`; the existing `piveau-hub-ui`/`piveau-hub-repo`
clients there are for vanilla piveau and do not fit `hdeu-auth`.

**Do not** make `data-user-grp` a default group in a shared realm: every Health-RI user would then get the
`data-user` role. Assign the groups explicitly instead.

Then set `KEYCLOAK_REALM=health-ri` and `KEYCLOAK_CLIENT_SECRET`, and restart `hdeu-auth` and `hdeu-access`.

## Admin account (optional)

`hdeu-auth`'s user, group and role management endpoints (`/users`, `/groups`, `/users/{id}/roles`, user deletion)
obtain an admin token with a username and password from the **master** realm (`admin-cli` client). Login,
browsing and catalogue management work without it. If you need those endpoints, create a dedicated master-realm
admin account and put it in `KEYCLOAK_ADMIN_USERNAME` / `KEYCLOAK_ADMIN_PASSWORD` in your local `.env` only.

## Checking the setup

1. `http://healthdata-local.com/auth/api/authenticate` should redirect to the Keycloak login page of your realm.
   An "Invalid client" or "Invalid redirect uri" page there means the client or its redirect URI is wrong.
2. After logging in, `http://healthdata-local.com/auth/api/me` returns your user and roles.
3. `docker logs hdeu-access` must not show `Auth initialization failed`, which would mean the JWKS URL derived from
   `KEYCLOAK_URL` and `KEYCLOAK_REALM` is unreachable.
