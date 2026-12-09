#!/usr/bin/env bash
# Regenerate Talos machine configs from SOPS secrets + patches into talos/_out/ (gitignored, contains secrets).
set -euo pipefail
cd "$(dirname "$0")"
# renovate: datasource=docker depName=ghcr.io/siderolabs/talosctl
VERSION=v1.14.8
# renovate: datasource=docker depName=ghcr.io/siderolabs/kubelet
K8S_VERSION=v1.37.3
SCHEMATIC=ffd4517dc0df0a9c622c37e5b326342173922790f712a01f4437e4df0bb0faf6
out=_out
rm -rf "$out"; mkdir -m 700 "$out"
vip=$(sops -d --extract '["data"]["ip_kube_api"]' ../components/private/private-values.sops.yaml)
talosctl gen config homelab "https://$vip:6443" \
  --with-secrets <(sops -d secrets.sops.yaml) \
  --install-image "factory.talos.dev/installer/${SCHEMATIC}:${VERSION}" \
  --kubernetes-version "${K8S_VERSION#v}" \
  --config-patch @patches/cluster.yaml \
  --config-patch-control-plane @<(sed "s/^name: VIP$/name: $vip/" patches/controlplane-common.yaml) \
  --config-patch-worker @patches/worker-common.yaml \
  -o "$out" --force
# Per-node: hostname + Tailscale extension config (SOPS-encrypted auth key, unique UDP port).
node() { # $1 = base config (controlplane|worker), $2 = node name
  local args=(--patch "@patches/$2.yaml")
  if [[ -f "patches/$2.tailscale.sops.yaml" ]]; then
    sops -d "patches/$2.tailscale.sops.yaml" > "$out/$2.tailscale.yaml"   # _out/ is 0700 + gitignored
    args+=(--patch "@$out/$2.tailscale.yaml")
  fi
  talosctl machineconfig patch "$out/$1.yaml" "${args[@]}" -o "$out/$2.yaml"
  rm -f "$out/$2.tailscale.yaml"
}
node controlplane burns
node worker homer
node worker lenny
for n in burns homer lenny; do talosctl validate --mode metal --config "$out/$n.yaml"; done
