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
  rd -->|delete files| media
  sn -->|delete files| media
  mt -->|read and write| db
  backup -->|nightly SQLite copy| nas
```

## Components

| Part | Role | State |
|---|---|---|
| `maintainerr` | Evaluates the rules, keeps the collections in Plex, tells Radarr or Sonarr to delete when the delay ends. Its UI holds the rules and the connections to the other apps | `maintainerr-config`: the SQLite database, the logs, and the copy of the UI that the image makes at each start |
| `config-backup` | Nightly online copy of the database to the NAS, the newest 14 stay | NAS |
| Leaving Soon, movies | Marked watched, not on the Plex watchlist, no label `Forever`. After 7 days Radarr unmonitors the movie and deletes its files | Plex collection on the home screen, rule in `maintainerr-config` |
| Leaving Soon, seasons | Every episode marked watched, no episode still to air, no label `Forever` on the show. After 7 days Sonarr unmonitors the season and deletes its files | Plex collection, rule in `maintainerr-config` |
| Leaving Tomorrow | Label `Done` on a movie or a show. After 1 day the same delete; for a show, all its seasons go | Plex collection, rule in `maintainerr-config` |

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

- **A collection before each delete.** The owner sees in Plex what goes next, and keeps an item with the label `Forever`, the watchlist, or by marking it unwatched.
- **Marked watched, not the watch history.** Plex adds no history entry when the owner marks an item watched by hand.
- **Only items that are not on the watchlist.** Seerr can request a deleted item again while it is still on the watchlist.
- **No recycle bin.** The collection is the only delay, so one place shows what goes next. The delete is final.
- **Forward-auth in front of the UI.** The UI can delete the library, and it has no login.
