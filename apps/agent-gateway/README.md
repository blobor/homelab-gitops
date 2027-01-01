# Agent Gateway

## Purpose

The gateway serves local Whisper transcription and translation over a dedicated tailnet endpoint. Clients discover permitted aliases with `GET /v1/models` and send an audio file and a `model` field to `POST /v1/audio/transcriptions`. For English translations, send the same fields to `POST /v1/audio/translations` with `model=whisper-large-v3`.

## Diagram

```mermaid
flowchart LR
    subgraph tailscale
        proxy[Tailscale proxy]
    end
    subgraph agent-gateway
        gateway[Agent Gateway]
    end
    subgraph transcription
        ovms[OVMS]
    end
    agent[Agent] -->|Tailscale| proxy
    proxy -->|HTTP| gateway
    gateway -->|HTTP with OVMS key| ovms
```

## Trust boundaries

Cilium accepts incoming connections only from the dedicated Tailscale proxy and permits outgoing traffic only to cluster DNS and OVMS. The listener checks the agent key against its SHA-256 hash. Each key has an explicit model allowlist. Both models permit discovery and transcription. Only Large permits translation because Turbo can return the original language. The upload size limit applies to all models.

The gateway translates each alias to its full OpenVINO model ID and sends the mounted OVMS credential upstream. Rotate the key in both `manifests/ovms.sops.yaml` and `../transcription/ovms.sops.yaml` together. Restart both workloads through GitOps so they read the new key.
