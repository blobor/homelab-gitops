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
| `cleanuparr` | Checks the torrents in the categories `movies` and `tv` (for Transmission, the last directory of the download path). Gives the label `unlinked` to a torrent whose files have no second hardlink, and removes it with its files when the seeding rule of its tracker is met. Its UI holds the settings and the rules, so the tracker names stay out of this repository | `cleanuparr-config`: the SQLite databases and the logs |
| `config-backup` | Nightly online copy of the databases to the NAS, the newest 14 stay | NAS |

## Trust boundaries

- Only `traefik-internal` serves the host. There is no public route.
- Cleanuparr has its own login in OIDC exclusive mode: only Authentik (public client with PKCE), only the group `cleanuparr-users`, and only the linked account. The password login is off. When Authentik is down: scale `cleanuparr` to 0, set `oidc_exclusive_mode` to 0 in the table `users` of `users.db`, and scale it to 1.
- The downloads are mounted read-only. Cleanuparr deletes only through the Transmission RPC.
- The Transmission password is in the database. It is entered in the UI and is not in this repository.
- Only the policy of Transmission lets `cleanuparr` in. The update check is off in the settings.

## Backup and restore

1. Scale `cleanuparr` to 0.
2. Unpack the newest `cleanuparr-*.tar.gz` from `k8s-backups/cleanuparr` into the volume, so that the `.db` files are in its root and belong to uid 1000.
3. Scale `cleanuparr` to 1.

## Decisions

- **A label, not a category, for unlinked torrents.** The download path of a torrent stays the same, and the label shows in Transmission which torrents wait for removal.
- **Seeding rules per tracker.** Each private tracker has its own minimum seeding time. A torrent from a tracker without a rule stays.
- **Min Seeders 2.** The last copy on a private tracker does not go away. Such a torrent is rare, has the label `unlinked`, and the owner removes it by hand.
- **OIDC exclusive mode, no forward-auth.** Authentik is the only way in, and a second login in front of it adds nothing. The way back without Authentik is the database flag above.
