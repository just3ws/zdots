# zdots Architecture Diagrams (Build-Time D2 / Graphviz SVGs)

- **Applies to version:** `0909026.M3`
- **Last verified:** `2026-11-28`
- **Reconfirm by:** `2027-02-26`

This directory holds the canonical build-time architecture diagrams for `zdots`, following the converged Panoramic View Labs (PVL) docs-as-code standard shared across `just3ws.github.io`, `phalanxduel`, `media-pipeline`, and `ztranscribe`:

- **Engine:** D2 (`d2 --layout=elk --theme=0 --dark-theme=200 --pad=24`) and Graphviz DOT (`dot -Tsvg`).
- **Build & drift check:** `zdots-diagrams build` / `zdots-diagrams check` (wired into `make docs-diagrams` and `tests/d2_diagrams.bats`).
- **Palette:** Warm editorial light-first (`#fffdf8`, `#f7efe1`, `#e6f4f1`, `#f8fafc`, `#f4f0e8`) with semantic teal (`#0f766e`), amber (`#b45309`), steel blue (`#2775a6`), and crimson (`#c7374f`), plus automatic dark-mode theme (`--dark-theme=200`).

## Diagram Index

### 1. Platform Ecosystem & Proof Terrains
Source: [platform-ecosystem.d2](platform-ecosystem.d2)

![Panoramic View Labs and zdots Root Platform](svg/platform-ecosystem.svg)

### 2. Platform Service Plane & Native Observability
Source: [service-plane-and-observability.d2](service-plane-and-observability.d2)

![zdots Platform Service Plane and Native Observability](svg/service-plane-and-observability.svg)

### 3. Local AI Surface, Hygiene Pipeline & Knowledge Layer
Source: [local-ai-and-knowledge-layer.d2](local-ai-and-knowledge-layer.d2)

![zdots Local AI Surface, Hygiene Pipeline, and Knowledge Layer](svg/local-ai-and-knowledge-layer.svg)

### 4. Local TLS Reverse Proxy & Active URL Routing
Source: [local-url-routing.d2](local-url-routing.d2)

![zdots Local TLS Reverse Proxy and Active URL Routing](svg/local-url-routing.svg)
