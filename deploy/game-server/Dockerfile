# Servidor de carrera de Toybolt. El contexto es la carpeta del export de Linux
# (builds/server); construir con tools/build_server.ps1.
FROM debian:bookworm-slim

# tini reenvía las señales: sin él, "docker stop" no detiene al proceso 1.
RUN apt-get update \
    && apt-get install -y --no-install-recommends tini \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --uid 10001 --create-home --home-dir /home/toybolt toybolt

COPY --chmod=755 toybolt_server.x86_64 /opt/toybolt/
COPY --chmod=644 toybolt_server.pck /opt/toybolt/

USER toybolt
EXPOSE 24565/udp
ENTRYPOINT ["/usr/bin/tini", "--", "/opt/toybolt/toybolt_server.x86_64", "--headless", "--no-header", "--"]
# Dentro del contenedor hay que escuchar en todas las interfaces; qué se publica
# fuera lo decide "docker run -p".
CMD ["--bind=*"]
