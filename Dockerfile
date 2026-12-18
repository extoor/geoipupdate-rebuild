# geoipupdate (github.com/maxmind/geoipupdate) built from the upstream release in ./src (fetch-upstream.sh), so the
# image has no known HIGH / CRITICAL vulnerability. Differences from upstream (upstream/Dockerfile, upstream/entry.sh):
#   - built with the current Go, pinned by digest (Dependabot proposes updates), static (CGO off), trimmed paths;
#   - runs on gcr.io/distroless/static-debian13:nonroot (CA certificates, no shell, no package manager) as 65532:65532,
#     so the root file system can be read-only;
#   - no entrypoint script and no sleep loop: geoipupdate reads the same GEOIPUPDATE_* variables itself, the container
#     runs once and exits (start it from cron / a systemd timer / a CronJob); so no HEALTHCHECK either;
#   - the database directory /usr/share/GeoIP belongs to 65532, no VOLUME (mount the directory to update there).
# The build context is the repository root; the upstream sources are in ./src.

FROM docker.io/library/golang:1.27.5-alpine3.25@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS build
ARG GEOIPUPDATE_VERSION
WORKDIR /src
ENV CGO_ENABLED=0 GOTOOLCHAIN=local GOFLAGS=-trimpath
COPY src/go.mod src/go.sum ./
RUN go mod download && go mod verify
COPY src/ ./
RUN test -n "$GEOIPUPDATE_VERSION" \
    && go build -ldflags "-s -w -X main.version=$GEOIPUPDATE_VERSION \
         -X main.defaultConfigFile=/etc/GeoIP.conf -X main.defaultDatabaseDirectory=/usr/share/GeoIP" \
         -o /out/geoipupdate ./cmd/geoipupdate \
    && mkdir -p /out/GeoIP

FROM gcr.io/distroless/static-debian13:nonroot@sha256:8ce6dd87e9823c5b48dcfb2c8604714ccb351ce59607327bcc4957448da279b5
COPY --from=build /out/geoipupdate /usr/bin/geoipupdate
COPY --from=build /src/LICENSE-MIT /src/LICENSE-APACHE /usr/share/doc/geoipupdate/
COPY --from=build --chown=65532:65532 /out/GeoIP /usr/share/GeoIP
USER 65532:65532
ENTRYPOINT ["/usr/bin/geoipupdate"]
CMD ["--verbose"]
