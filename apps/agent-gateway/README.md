# Agent Gateway

## Purpose

The gateway listens on a dedicated tailnet endpoint. Its route list is empty, so callers cannot reach any backend.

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
    gateway -.->|HTTP access allowed by Cilium| ovms
```

## Trust boundaries

Cilium accepts incoming connections only from the dedicated Tailscale proxy and permits outgoing traffic only to cluster DNS and OVMS. OVMS accepts pod traffic from the internal Traefik instance and Agent Gateway. The listener requires a valid API key. Each key is stored as a SHA-256 hash and identifies an individual agent. The deployment mounts no backend credentials.
