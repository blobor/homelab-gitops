# TeslaMate

TeslaMate records the drives, charges and state of the car and keeps the history in PostgreSQL. Tesla does not keep this history: data that TeslaMate does not record while it is down is lost. Grafana shows the history.

## Diagram

```mermaid
flowchart LR
  user([Browser on the LAN or the tailnet])
  subgraph internet [Internet]
    tesla[Tesla Owner API and stream]
    geo[Nominatim, elevation tiles]
  end
  subgraph traefik [traefik]
    ingress[traefik-internal]
  end
  subgraph authentik [authentik]
    ak[Authentik embedded outpost]
  end
  subgraph teslamate [teslamate]
    tm[teslamate]
    gf[teslamate-grafana]
    db[(teslamate-db)]
    dump[postgres-dump]
  end
  nas[(NAS k8s-backups)]

  user -->|HTTPS| ingress
  ingress -->|forward-auth| ak
  ingress -->|tesla| tm
  ingress -->|tesla-grafana| gf
  gf -->|OIDC with PKCE| ak
  tm -->|poll and stream| tesla
  tm -->|addresses, elevation| geo
  tm -->|read and write| db
  gf -->|read only| db
  dump -->|nightly pg_dump| nas
```

## Components

| Part | Role | State |
|---|---|---|
| `teslamate` | Polls the car, reads the stream during a drive, writes to the database. Its UI holds the Tesla sign-in, geofences and settings | None in the pod. One replica: a second one would wake the car more often and write each record twice |
| `teslamate-db` | All history, and the Tesla tokens, encrypted with `ENCRYPTION_KEY` | CloudNativePG, two instances |
| `teslamate-grafana` | The dashboards that come with the image | None: `emptyDir`. Dashboards come from the image, users from Authentik |
| `postgres-dump` | Nightly dump to the NAS, the newest 14 stay | NAS |

## Trust boundaries

- Only `traefik-internal` serves the two hosts. There is no public route.
- The TeslaMate UI has no login of its own. Traefik asks the Authentik embedded outpost first (`middleware.yaml`), and only the group `teslamate-users` gets in.
- Grafana logs in through Authentik OIDC, same group. The local `admin` (password in `teslamate.sops.yaml`) is for emergencies only.
- Grafana reads the database as `teslamate_grafana`, which has only `pg_read_all_data`.
- The `teslamate` pod holds the Tesla tokens, so its egress goes only to DNS, its database and the hosts in `networkpolicy.yaml`.
- Data collection does not depend on Authentik: if Authentik is down, only the UI and Grafana are unavailable.

## Backup and restore

The dump has the tokens, but not `ENCRYPTION_KEY`. Without the key, the history stays readable and the Tesla sign-in must be done again.

A restore needs a superuser, because `earthdistance` is not a trusted extension:

1. Scale `teslamate` to 0.
2. As `postgres` in a new, empty `teslamate` database: `CREATE EXTENSION cube WITH SCHEMA public; CREATE EXTENSION earthdistance WITH SCHEMA public;`
3. `pg_restore --no-owner --role=teslamate -d teslamate <dump>`
4. Scale `teslamate` to 1.

## Upgrades

- `teslamate/teslamate` and `teslamate/grafana` update together. The migrations run at the start and cannot be undone, so take a dump first (the Renovate pull request says how).
- A release that changes the `cube` or `earthdistance` extension needs `superuser: true` on the `teslamate` role in `database.yaml` for its first start.

## Decisions

- **Owner API, not the Fleet API.** It is free and has the stream, so the data has the best resolution. It is not an official API. If Tesla stops it, the `TESLA_API_HOST` and `TESLA_AUTH_*` variables switch TeslaMate to the Fleet API; the database stays the same.
- **Forward-auth in front of the UI.** The UI can sign out of the Tesla account and shows where the car is, and it has no login.
- **A separate Grafana.** The dashboards depend on the image that comes with them, and the cluster Grafana stays free of a second database.
- **Superuser only when the migrations need it.** The role has all rights in PostgreSQL while it is a superuser.
