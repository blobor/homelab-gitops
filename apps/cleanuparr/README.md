# Cleanuparr

Cleanuparr removes a torrent from Transmission, with its files, when the library no longer uses it and the tracker's seeding time is over. Maintainerr deletes the library copy; Cleanuparr frees the space of the download.

## Diagram

```mermaid
flowchart LR
  user([Browser on the LAN or the tailnet])
  subgraph traefik [traefik]
    ingress[traefik-internal]
  end
  subgraph authentik [authentik]
    ak[Authentik]
  end
  subgraph cleanuparr [cleanuparr]
    cl[cleanuparr]
    db[(cleanuparr-config)]
    backup[config-backup]
  end
  subgraph transmission [transmission]
    tr[transmission]
  end
  nas[(NAS k8s-backups)]
  media[(NAS media)]

  user -->|HTTPS| ingress
  ingress -->|cleanuparr| cl
  cl -->|OIDC with PKCE| ak
  cl -->|RPC: label, remove with data| tr
  cl -->|read only: hardlink count| media
  tr -->|delete files| media
  cl -->|read and write| db
  backup -->|nightly SQLite copy| nas
```

## Components

| Part | Role | State |
|---|---|---|
| `cleanuparr` | Checks the torrents of Transmission on a schedule, labels the unlinked ones, removes them by the seeding rules. Its UI holds the settings and the rules | `cleanuparr-config`: the SQLite databases and the logs |
| `config-backup` | Nightly online copy of the databases to the NAS, the newest 14 stay | NAS |

## Rules

The rules are in the database, not in this repository: the tracker names stay private.

1. Only the categories `movies` and `tv` are checked. For Transmission, the category is the last directory of the download path.
2. A torrent whose files have no second hardlink gets the Transmission label `unlinked`. Its category does not change.
3. One seeding rule for each tracker selects the label `unlinked` and the tracker domain. When the torrent has seeded for the hours of that tracker, Transmission removes it with its files.
4. Min Seeders is 2: a torrent where this client is the last seeder stays until another seeder comes, or until the owner removes it by hand.
5. A torrent from a tracker without a rule stays.

## Trust boundaries

- Only `traefik-internal` serves the host. There is no public route.
- Cleanuparr has its own login. The owner signs in through Authentik (OIDC, public client with PKCE), and only the group `cleanuparr-users` gets in. The local password stays as the way in when Authentik is down.
- The downloads are mounted read-only. Cleanuparr deletes only through the Transmission RPC.
- The Transmission password is in the database. It is entered in the UI and is not in this repository.
- Only the policy of Transmission lets `cleanuparr` in. The update check is off in the settings.

## Backup and restore

1. Scale `cleanuparr` to 0.
2. Unpack the newest `cleanuparr-*.tar.gz` from `k8s-backups/cleanuparr` into the volume, so that the `.db` files are in its root and belong to uid 1000.
3. Scale `cleanuparr` to 1.

## Decisions

- **A label, not a category, for unlinked torrents.** The download path of a torrent stays the same, and the label shows in Transmission which torrents wait for removal.
- **Seeding rules per tracker.** Each private tracker has its own minimum seeding time.
- **Min Seeders 2.** The last copy on a private tracker does not go away. Such a torrent is rare and has the label `unlinked`.
- **Own login with OIDC, no forward-auth.** Cleanuparr has a login of its own, and a second login in front of it adds nothing.
