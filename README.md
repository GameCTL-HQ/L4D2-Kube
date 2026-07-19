# Left4Dead2-Kube

From-scratch Left 4 Dead 2 dedicated server image for Kubernetes (GameCTL).

- **Sources:** Debian's official base and Valve's official steamcmd tarball.
  No community images.
- **Fleet NFS-install model:** the game (~11GB, app `222860`, anonymous)
  installs to the persistent volume at `$DATA_DIR/.gamectl/install` on first
  boot; steam state persists beside it. Normal boots never run steamcmd —
  `UPDATE_ON_START=true` updates on the next restart.
- **Config:** `server.cfg` is generated from env each boot while
  `GAMECTL_MANAGE_CONFIG=1` (set `0` to hand-manage it on the volume).

| Env | Default | Meaning |
| --- | --- | --- |
| `SERVER_NAME` | `GameCTL L4D2` | Browser hostname |
| `SERVER_PASSWORD` | *(empty)* | Join password |
| `RCON_PASSWORD` | *(empty)* | RCON (omit to disable) |
| `GAME_PORT` | `27015` | UDP+TCP game port |
| `MAX_PLAYERS` | `8` | Slots |
| `START_MAP` | `c2m1_highway` | Boot map |
| `EXTRA_CFG` | *(empty)* | Extra server.cfg lines |

Image: `ghcr.io/gamectl-hq/left4dead2-kube` (Actions-built).
Pairs with [GameCTL](https://github.com/GameCTL-HQ/GameCTL); expose with
MetalLB or [ProxyCTL](https://github.com/GameCTL-HQ/ProxyCTL).
