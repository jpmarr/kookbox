FROM debian:trixie-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends snapserver \
 && rm -rf /var/lib/apt/lists/*
USER _snapserver
ENTRYPOINT ["snapserver", "-c", "/etc/snapserver.conf", "--server.datadir=/var/lib/snapserver"]
