# Maintainerr

Maintainerr deletes watched media from the library, so that the whole user flow stays in Plex. A watched item goes into a Plex collection first and is deleted only when the delay of its rule ends.

## Diagram

```mermaid
flowchart LR
  user([Browser on the LAN or the tailnet])
  subgraph internet [Internet]
    plextv[plex.tv]
  end
  subgraph traefik [traefik]
    ingress[traefik-internal]
  end
  subgraph authentik [authentik]
    ak[Authentik embedded outpost]
  end
  subgraph maintainerr [maintainerr]
    mt[maintainerr]
    db[(maintainerr-config)]
    backup[config-backup]
  end
  subgraph plex [plex]
    pms[plex]
  end
  subgraph radarr [radarr]
    rd[radarr]
  end
  subgraph sonarr [sonarr]
    sn[sonarr]
  end
  subgraph seerr [seerr]
    sr[seerr]
  end
  nas[(NAS k8s-backups)]
  media[(NAS media)]

  user -->|HTTPS| ingress
  ingress -->|forward-auth| ak
  ingress -->|maintainerr| mt
  mt -->|sign-in| plextv
  mt -->|watch state, labels, watchlist, collections| pms
  mt -->|delete, unmonitor| rd
  mt -->|delete, unmonitor| sn
  mt -->|request state| sr
  rd -->|move to the recycle bin| media
  sn -->|move to the recycle bin| media
  mt -->|read and write| db
  backup -->|nightly SQLite copy| nas
```

## Components

| Part | Role | State |
|---|---|---|
| `maintainerr` | Evaluates the rules, keeps the collections in Plex, tells Radarr or Sonarr to delete when the delay ends. Its UI holds the rules and the connections to the other apps | `maintainerr-config`: the SQLite database, the logs, and the copy of the UI that the image makes at each start |
| `config-backup` | Nightly online copy of the database to the NAS, the newest 14 stay | NAS |

## Rules

The rules are in the database, not in this repository: Maintainerr cannot read them from a file.

| Rule | Selects | Action |
|---|---|---|
| Movies | Watched by the owner, not on the Plex watchlist, no label `Залишити` | Collection «Скоро зникне» for 7 days, then delete the files and unmonitor |
| Seasons | All episodes of the season watched, no label `Залишити` | Collection for 7 days, then delete the season and unmonitor it |
| Manual | Label `Видалити` | Collection for 1 day, then delete |

Radarr and Sonarr move the deleted files to their recycle bin and empty it after 7 days. The space is free only when the torrent goes too: the torrent cleanup sees that its files have no hardlink in the library any more.

## Trust boundaries

- Only `traefik-internal` serves the host. There is no public route.
- The UI has no login of its own. Traefik asks the Authentik embedded outpost first (`middleware.yaml`), and only the group `maintainerr-users` gets in.
- Maintainerr mounts no media. It deletes only through the Radarr and Sonarr APIs.
- The Plex token and the API keys of Radarr, Sonarr and Seerr are in the database. They are entered in the UI and are not in this repository.
- The policies of Plex, Radarr, Sonarr and Seerr let `maintainerr` in. Egress is open, because the Plex sign-in goes through plex.tv. Telemetry is off in the settings.

## Backup and restore

1. Scale `maintainerr` to 0.
2. Unpack the newest `maintainerr-*.tar.gz` from `k8s-backups/maintainerr` into the volume, so that `maintainerr.sqlite` is in its root and belongs to uid 1000.
3. Scale `maintainerr` to 1. The image makes the UI copy again at the start.

## Decisions

- **A collection before each delete.** The owner sees in Plex what goes next and keeps it with a label.
- **Only items that are not on the watchlist.** Seerr can request a deleted item again while it is still on the watchlist.
- **The recycle bin as a second safety net.** If a rule selects too much, the files come back with a move.
- **Forward-auth in front of the UI.** The UI can delete the library, and it has no login.
