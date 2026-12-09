# AGENTS.md

Instructions for coding agents that work in this repository. `README.md` is the overview for people.

GitOps configuration for a home Kubernetes cluster: Talos Linux on Proxmox, Argo CD (app-of-apps), Cilium, Traefik.

## This repository is public

Every commit is public and stays in the history. A later commit does not remove a leak.

### Secrets

- Put secret values only in `*.sops.yaml` files (SOPS + age, rules in `.sops.yaml`). A `secret-generator.yaml` (`kind: ksops`) next to the file loads it.
- Workloads read secrets with `secretKeyRef` or from a mounted file. Do not copy a secret value into a manifest, Helm values, a ConfigMap, a comment, a commit message or PR text.
- Do not decrypt a secret and do not print a decrypted value unless the owner tells you to. Edit secrets with `sops <file>`. Do not write decrypted copies to disk.
- `.gitattributes` sets the `sopsdiffer` text conversion. On a machine with the age key, `git diff`, `git show` and `git log -p` print decrypted secrets. Add `--no-textconv` to these commands.
- Do not weaken the guard rails without the owner's approval: `.gitignore`, `.gitleaks.toml`, `.pre-commit-config.yaml`, `.sops.yaml`.

### Private data

Allowed in plain text:

- node and host names
- the time zone
- cluster-internal names and addresses (`*.svc`, pod and service CIDRs)

Not allowed in plain text in any file, comment, commit message or PR text:

- the domain and its subdomains
- IP addresses of the home network: public addresses, private LAN addresses, the VLAN layout
- the tailnet name (`*.ts.net`)
- names of people, email addresses, phone numbers, chat or account IDs
- location data: coordinates, address, city
- MAC addresses, serial numbers, hardware IDs
- absolute paths from a local machine (`/home/<user>/...`)
- references to private notes, plans or tickets

The domain and the home network addresses come from `components/private` (see "Private values"). If a change needs a value that is not in that component, stop and ask the owner. Do not choose a workaround on your own.

A hash is not protection: anyone can test a guessed email address against its hash. Do not commit a hash in place of the value.

### If you find a leak

Stop. Tell the owner what it is and where it is, and do not repeat the value. Do not fix it on your own with a new commit or a history rewrite. The owner decides on rotation and history cleanup.

## Repository map

| Path | Content |
|---|---|
| `bootstrap/` | Applied by hand once: Argo CD Helm values and the root Application |
| `clusters/springfield/` | One Argo CD `Application` per component, listed in `kustomization.yaml`. Cluster entry point |
| `platform/<component>/` | Cluster infrastructure (CNI, ingress, certificates, storage, monitoring) |
| `apps/<app>/` | User workloads |
| `components/private/` | Private values in one SOPS file, and the kustomize rules that put them into manifests |
| `talos/` | Talos machine config patches, encrypted machine secrets, `gen-configs.sh` |
| `renovate.json5` | Dependency update rules |

## How a component is wired

Each file in `clusters/springfield/` uses one of three patterns:

1. **Kustomize directory.** `source.path: apps/<app>`. Example: `apps/paperless`.
2. **Upstream Helm chart with values from this repository.** Sources: the chart, this repository as `ref: values` with `$values/<dir>/values.yaml`, and optionally `<dir>/manifests` for extra resources. Example: `apps/authentik`.
3. **Upstream Helm chart without a values file.** Settings, if any, are in the Application. Example: `clusters/springfield/cloudnative-pg.yaml`.

Chart versions are pinned in `targetRevision` in `clusters/springfield/`. Add a new file to `clusters/springfield/kustomization.yaml`: Argo CD deploys only the files in that list.

## Conventions

- **Namespace:** one per app, with the name of the app. Set it in the Application and in `kustomization.yaml`.
- **Files:** name a file after its content: `deployment.yaml`, `service.yaml`, `storage.yaml`, `database.yaml`, `networkpolicy.yaml`, `backup.yaml`, `<app>.sops.yaml`, `secret-generator.yaml`.
- **Labels:** `app: <name>` on workloads and in selectors.
- **Images:** pin a tag. Do not use `latest`. For an image in Helm values, put a `# renovate: datasource=... depName=...` comment on the line above.
- **Database:** CloudNativePG `Cluster` named `<app>-db`. The app reads credentials from the `<app>-db-app` Secret and connects to `<app>-db-rw`.
- **Network policy:** `CiliumNetworkPolicy`, one per workload. A new app gets its policies in its first commit.
- **Ingress, internal:** `Ingress` with `ingressClassName: traefik-internal` and host `<name>`, without the domain. For a Helm chart, disable the Ingress of the chart and write the `Ingress` in `<dir>/manifests`.
- **Ingress, public:** Traefik `IngressRoute` with `ingressClassName: traefik-public` and ``Host(`<name>`)``, without the domain. An app is public only when the owner asks for it.
- **SSO:** Authentik blueprint `apps/authentik/manifests/blueprint-<app>.yaml`, listed in `apps/authentik/values.yaml`. The client secret comes from the Authentik SOPS Secret.
- **Least privilege:** give a new workload only the access it needs: network policy, SSO group, no extra mounts or permissions.

Copy the structure of the nearest existing app, but not its private values (see "Private data"). Do not introduce a new pattern without the owner's approval.

## Private values

`components/private` holds the private values and puts them into the manifests when Argo CD builds a directory. A directory uses it with `components: [<path>/components/private]` in its `kustomization.yaml`.

| File | Content |
|---|---|
| `private-values.sops.yaml` | The values, encrypted. A key name starts with its type: `domain_`, `ip_`, `lb_`, `cidr_` |
| `hosts.yaml` | Short host names. The build extends each one to a full host, for a string that holds a host in the middle |
| `kustomization.yaml` | The rules for every directory: the host of each `Ingress` and the server of each NFS `PersistentVolume` |
| `check.sh` | The pre-commit check of Ingress hosts and NFS servers |

- Write a placeholder in the manifest: the host without the domain (`host: paper`), `server: NAS`, `LB` for a load balancer address. A rule replaces the field, or one part of it, and does not read the placeholder.
- A rule for one named object goes into `replacements` in the `kustomization.yaml` of its directory. Copy a rule from a directory with the same case: `apps/ghostfolio` for a URL in an env value, `apps/plex` for a load balancer address, `apps/authentik/manifests` for a Traefik route and a blueprint.
- A name in `[name=...]` is a regular expression. Anchor it: `[name=^ROOT_URL$]`.
- A config file or a script cannot take a rule. Read the value from an environment variable, and let a rule set the variable. Examples: `apps/glance`, `apps/nextcloud`.
- Helm values cannot take a rule. Move the object into `<dir>/manifests`, or let the chart read an environment variable from a ConfigMap that a rule fills in. Example: `apps/kite`. If the chart must get the value itself, put a placeholder in `valuesObject` of the Application and the rule in `clusters/springfield/kustomization.yaml`. Example: `clusters/springfield/monitoring.yaml`.
- `talos/gen-configs.sh` reads the address of the Kubernetes API from `private-values.sops.yaml` and puts it in place of `VIP`.
- A new value needs the age key. If a change needs one, stop and ask the owner.

## Service documentation

Each service describes itself in a `README.md` in its own directory (`apps/<app>/`, `platform/<component>/`). The README tells a person what the YAML cannot: how the parts connect and why they are built so.

- A new service gets its README in its first pull request.
- A pull request that changes the architecture of a service also changes its README. Architecture: a component, an ingress or egress path, authentication, storage, backups, an external dependency. A version update is not a change of architecture.
- Older services get a README one at a time, the complex ones first.

Sections, in this order. Leave out a section that has no content.

1. **Purpose.** One or two sentences.
2. **Diagram.** A mermaid `flowchart`. A `subgraph` for each namespace and one for the internet, `[( )]` for a store of data, the protocol or the authentication as the label of an arrow, a dotted arrow for a part that does not exist yet.
3. **Components.** A table: part, role, where its state is.
4. **Trust boundaries.** Who can connect, where the egress goes, where the secrets are.
5. **Backup and restore.** The steps of a restore.
6. **Upgrades.** Only the steps that are not usual.
7. **Decisions.** Three to five points: the decision and the reason.

Do not write versions, sizes or resource values: they are in the YAML and a copy goes out of date. The rules of "Private data" apply: write a host without the domain (`tesla`), no addresses, no references to private notes.

## Comments

Write comments in English. The default is no comment. Add one only for a line that looks wrong or surprising when read alone. The reason for a change goes into the commit message.

## Check a change

- `pre-commit run --all-files` runs gitleaks, the SOPS encryption check and the check of Ingress hosts, NFS servers and the Application list. Run `pre-commit install` once per clone.
- Argo CD builds kustomize directories with `--enable-alpha-plugins --enable-exec` (KSOPS). A local build with these options needs the age key and prints decrypted Secrets. Ask the owner first and do not print the output.
- There is no CI. The local checks are the only automatic guard.

## Git and pull requests

- Conventional Commits: `type(scope): summary` in lower case. The scope is the component name.
- Work on a branch `type/topic` and open a pull request to `main`. Merge with squash.
- Show the owner the commit message and the list of files, and wait for approval before each commit.
- One concern per pull request. Extras go into separate commits.
- Do not add tool or AI attribution to commits, pull requests or comments.
- Renovate owns version updates. Do not change a version by hand unless the owner asks.
- Changes reach the cluster only through Git. Argo CD syncs `main` with prune and self-heal. Do not apply or edit live objects.
