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
    agent[Agent] -->|Tailscale| proxy
    proxy -->|HTTP| gateway
```

## Trust boundaries

Cilium accepts incoming connections only from the dedicated Tailscale proxy and permits outgoing traffic only to cluster DNS. The listener requires a valid API key. Each key is stored as a SHA-256 hash and identifies an individual agent. The deployment mounts no backend credentials.
