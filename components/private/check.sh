#!/usr/bin/env bash
# Each Ingress host and NFS server must take its private value from this component.
rc=0
for f in $(git grep -lE '^kind: (Ingress|PersistentVolume)$' -- '*.yaml'); do
  grep -qs components/private "$(dirname "$f")/kustomization.yaml" || { echo "$f: add components/private to kustomization.yaml"; rc=1; }
  grep -qE '^\s*(- )?hosts?: \[?[^. ]+(\.[^. ]+){2}' "$f" && { echo "$f: write the host without the domain"; rc=1; }
  grep -E '^\s+server: ' "$f" | grep -qv 'server: NAS$' && { echo "$f: write 'server: NAS'"; rc=1; }
done
exit $rc
