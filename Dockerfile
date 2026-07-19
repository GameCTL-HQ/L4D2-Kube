# GameCTL Left 4 Dead 2 dedicated server image — built from scratch so
# GameCTL controls exactly what runs.
#
# Sources: Debian's official base and Valve's official steamcmd tarball.
# Fleet NFS-install model: the game (~11GB, app 222860, anonymous) installs
# to the persistent volume at $DATA_DIR/.gamectl/install on first boot;
# steam state persists beside it so reschedules never re-download. srcds is
# 32-bit, hence the i386 runtime libs.
FROM debian:12-slim

RUN dpkg --add-architecture i386 && apt-get update \
    && apt-get install -y --no-install-recommends \
       ca-certificates curl tini \
       lib32gcc-s1 lib32stdc++6 libcurl4:i386 \
    && rm -rf /var/lib/apt/lists/* \
    && useradd -u 1000 -d /home/steam -m -s /bin/bash steam \
    && mkdir -p /opt/steamcmd && cd /opt/steamcmd \
    && curl -fsSL https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz | tar xz \
    # Prime steamcmd at BUILD time: self-update + client libs land in the
    # image permanently, so fast-boot pods (which skip steamcmd) still have
    # a valid steamclient.so for the game to dlopen, and first runs skip
    # the cold-start self-update race.
    && /opt/steamcmd/steamcmd.sh +quit

COPY entrypoint.sh /usr/local/bin/entrypoint
RUN chmod +x /usr/local/bin/entrypoint

EXPOSE 27015/udp 27015/tcp
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint"]
