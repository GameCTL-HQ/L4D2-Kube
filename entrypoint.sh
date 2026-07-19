#!/usr/bin/env bash
# GameCTL Left 4 Dead 2 entrypoint. The game lives on the volume at
# $DATA_DIR/.gamectl/install; a normal boot never runs steamcmd —
# UPDATE_ON_START=true updates once (GameCTL toggle). server.cfg is
# regenerated from env each boot while GAMECTL_MANAGE_CONFIG=1.
set -euo pipefail

DATA="${DATA_DIR:-/data}"
uid="${UID:-1000}"; gid="${GID:-1000}"
port="${GAME_PORT:-27015}"
maxplayers="${MAX_PLAYERS:-8}"
startmap="${START_MAP:-c2m1_highway}"
appid="${STEAM_APPID:-222860}"
gamedirname="${SRCDS_GAME:-left4dead2}"

GAMEDIR="$DATA/.gamectl/install"
echo "gamectl: entrypoint starting (data: $DATA)"
mkdir -p "$GAMEDIR" "$DATA/.gamectl/steamhome"
chown "$uid:$gid" "$DATA" "$DATA/.gamectl" 2>/dev/null || true
# Fix ownership of files dropped onto the share as root — kubelet does not
# apply fsGroup to NFS volumes (see Necesse-Kube d4b719f). Mismatched files
# only; the install tree is swept too since srcds writes inside it (cfg,
# addons, logs) — first boot is empty so this stays cheap.
find "$DATA" -path "$DATA/.gamectl/steamhome" -prune -o ! -user "$uid" -exec chown "$uid:$gid" {} + 2>/dev/null || true

steamcmd_update() {
  for i in 1 2 3 4 5 6; do
    # L4D2 quirk (app 222860): the app config gates a plain linux app_update
    # behind "Invalid platform". The known-good sequence (same one the srcds
    # community images use) is a windows-platform pass first — it primes the
    # manifest — then the linux pass swaps in the Linux server binaries.
    if [ "$appid" = "222860" ] && [ ! -x "$GAMEDIR/srcds_run" ]; then
      HOME="$DATA/.gamectl/steamhome" /opt/steamcmd/steamcmd.sh \
        +force_install_dir "$GAMEDIR" +login anonymous \
        +@sSteamCmdForcePlatformType windows +app_update "$appid" validate +quit || true
    fi
    HOME="$DATA/.gamectl/steamhome" /opt/steamcmd/steamcmd.sh \
      +force_install_dir "$GAMEDIR" +login anonymous \
      +@sSteamCmdForcePlatformType linux +app_update "$appid" validate +quit && return 0
    echo "gamectl: steamcmd attempt $i failed — clearing appcache and retrying" >&2
    rm -rf "$DATA/.gamectl/steamhome/Steam/appcache" 2>/dev/null || true
    [ "$i" -ge 4 ] && { echo "gamectl: resetting steam state" >&2; rm -rf "$DATA/.gamectl/steamhome/Steam" 2>/dev/null || true; }
    sleep 10
  done
  return 1
}

need_install=0
[ -x "$GAMEDIR/srcds_run" ] || need_install=1
if [ "$need_install" = "1" ] || [ "$(echo "${UPDATE_ON_START:-false}" | tr '[:upper:]' '[:lower:]')" = "true" ]; then
  echo "gamectl: installing/updating app $appid into $GAMEDIR"
  steamcmd_update || { [ "$need_install" = "0" ] && echo "gamectl: WARN update failed, starting existing install" || { echo "ERROR: install failed" >&2; exit 1; }; }
else
  echo "gamectl: existing install found — starting without steamcmd (set UPDATE_ON_START=true to update)"
fi

# srcds looks for steamclient.so under ~/.steam/sdk32 (32-bit).
mkdir -p /home/steam/.steam/sdk32
ln -sf /opt/steamcmd/linux32/steamclient.so /home/steam/.steam/sdk32/steamclient.so
chown -R "$uid:$gid" /home/steam 2>/dev/null || true

# --- server.cfg (GameCTL-managed; set GAMECTL_MANAGE_CONFIG=0 to hand-manage) ---
CFG="$GAMEDIR/$gamedirname/cfg/server.cfg"
if [ "${GAMECTL_MANAGE_CONFIG:-1}" = "1" ] || [ ! -f "$CFG" ]; then
  mkdir -p "$(dirname "$CFG")"
  echo "gamectl: writing server.cfg (hostname: ${SERVER_NAME:-GameCTL L4D2})"
  {
    echo "hostname \"${SERVER_NAME:-GameCTL L4D2}\""
    echo "sv_password \"${SERVER_PASSWORD:-}\""
    [ -n "${RCON_PASSWORD:-}" ] && echo "rcon_password \"${RCON_PASSWORD}\""
    echo "sv_steamgroup_exclusive 0"
    echo "sv_allow_lobby_connect_only 0"
    echo "motd_enabled 1"
    echo "${EXTRA_CFG:-}"
  } > "$CFG"
  chown "$uid:$gid" "$CFG" 2>/dev/null || true
fi

run=("$GAMEDIR/srcds_run" -game "$gamedirname" -port "$port" -ip 0.0.0.0
  +maxplayers "$maxplayers" +map "$startmap" -norestart)

echo "gamectl: starting srcds ($gamedirname) — map ${startmap}, ${port}/udp, ${maxplayers} slots"
cd "$GAMEDIR"
if [ "$(id -u)" = "0" ]; then
  exec setpriv --reuid "$uid" --regid "$gid" --clear-groups env HOME=/home/steam "${run[@]}"
else
  exec env HOME=/home/steam "${run[@]}"
fi
