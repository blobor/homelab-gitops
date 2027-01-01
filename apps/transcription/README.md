# Transcription

## Purpose

OpenVINO Model Server (OVMS) serves Whisper Large and Turbo on the same GPU. Clients select a model by sending its full ID from `GET /v1/models` in the `model` field of `POST /v1/audio/transcriptions`.

## Diagram

```mermaid
flowchart LR
    subgraph Internet
        hf[Hugging Face]
    end
    subgraph transcription
        init[Model preparation] -->|Write| models[(Model volume)]
        ovms[OVMS] -->|Read weights and cache compiled models| models
    end
    subgraph traefik
        ingress[Internal Traefik]
    end
    subgraph agent-gateway
        gateway[Agent Gateway]
    end
    init -->|HTTPS| hf
    ingress -->|HTTP with API key| ovms
    gateway -->|HTTP with API key| ovms
```

## Components

| Part | Role | State |
|---|---|---|
| Init container | Fetch model files and prepare GPU graphs | Shared model volume |
| OVMS | Load the requested model on demand | Catalog in a ConfigMap, compiled cache on the model volume |

## Trust boundaries

Cilium permits incoming pod traffic from internal Traefik and Agent Gateway. The internal `transcribe` ingress exposes the audio and model endpoints. OVMS reads its API key from a SOPS-managed Secret. [Agent Gateway](../agent-gateway/README.md) uses a separate copy of that key and maps client aliases to full model IDs.

## Upgrades

The deployment replaces the running pod before preparing models. Transcription is unavailable during downloads. Readiness can pass while both models are unloaded. After rollout, check both IDs in the catalog and transcribe a short recording with each to verify GPU initialization.

## Decisions

- OVMS manages each model as a separate group to limit GPU memory use. Switching models waits for active requests to finish. After idle unload, the next transcription waits for the model to load again.
- The persistent volume lets OVMS reuse downloaded weights and compiled GPU artifacts after pod replacement.
- OVMS exposes upstream model IDs so clients can choose the exact model. Keep Large available because Turbo made errors on short commands.
