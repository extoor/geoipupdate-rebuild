**English** | [Українська](README.uk.md) | [Русский](README.ru.md)

# geoipupdate-rebuild

[![image](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/image.yml/badge.svg)](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/image.yml)
[![image scan](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/scan.yml/badge.svg)](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/scan.yml)
[![checks](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/checks.yml/badge.svg)](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/checks.yml)
[![upstream](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/upstream.yml/badge.svg)](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/upstream.yml)
[![license](https://img.shields.io/github/license/extoor/geoipupdate-rebuild)](LICENSE)

[geoipupdate](https://github.com/maxmind/geoipupdate) (downloads and updates MaxMind GeoIP2 / GeoLite2 databases),
built from the upstream release without known HIGH / CRITICAL vulnerabilities, without a shell, as a non-root user.

Image: `ghcr.io/extoor/geoipupdate-rebuild`, linux/amd64 and linux/arm64.

## Why

The upstream image 8.0.0 has 37 HIGH / CRITICAL findings (trivy): Alpine packages and a binary built with an older
Go. It also runs as root and keeps a shell loop running between updates.

## What differs from upstream

| | upstream | this image |
|---|---|---|
| Build | `alpine:3` (unpinned) | current Go and `distroless/static-debian13:nonroot`, both pinned by digest (Dependabot) |
| User | root | 65532:65532, read-only root file system works |
| Shell, package manager | yes (and `jq`) | no |
| Run | entrypoint script, update every `GEOIPUPDATE_FREQUENCY` hours in a loop | one update, then exit: schedule it outside (cron, systemd timer, CronJob) |
| Settings | `GEOIPUPDATE_*` (script checks them) | `GEOIPUPDATE_*` read by geoipupdate itself; no config file in the image |
| Health check | `healthcheck.sh` | none (the container does not stay up); the exit code says how the run went |
| Data | `VOLUME /usr/share/GeoIP` | `/usr/share/GeoIP` owned by 65532, no `VOLUME` |

Variables: `GEOIPUPDATE_ACCOUNT_ID`, `GEOIPUPDATE_LICENSE_KEY` (or their `_FILE` forms), `GEOIPUPDATE_EDITION_IDS`
(space-separated), optional `GEOIPUPDATE_DB_DIR` (default `/usr/share/GeoIP`), `GEOIPUPDATE_VERBOSE`,
`GEOIPUPDATE_RETRY_FOR`, `GEOIPUPDATE_PROXY`, … ([upstream docs](https://github.com/maxmind/geoipupdate/blob/main/doc/docker.md)).

Config file trap: the distribution packages install `/etc/GeoIP.conf` with `YOUR_ACCOUNT_ID_HERE`; when that file
exists, geoipupdate reads it before the variables and stops with `invalid account ID format`. This image has no such
file. With 8.0.0, do not set an empty `GEOIPUPDATE_*_FILE` next to the plain variable either (same error).

## Tags

- `<version>-sec` (e.g. `8.0.0-sec`), `<version>-sec-r<n>` for a rebuild of the same upstream version with changes
  here (see [CHANGELOG.md](CHANGELOG.md)); pin it with its digest;
- `latest` and `sha-<commit>` from `main`; `weekly-<date>` from the weekly rebuild (current base images).

## Usage (docker compose, run from cron)

```yaml
services:
  geoipupdate:
    image: ghcr.io/extoor/geoipupdate-rebuild:8.0.0-sec@sha256:<digest>
    profiles: [tools]                       # not started by `docker compose up`
    env_file: [geoip.env]                   # git-ignored: GEOIPUPDATE_ACCOUNT_ID, GEOIPUPDATE_LICENSE_KEY
    environment:
      GEOIPUPDATE_EDITION_IDS: GeoLite2-City GeoLite2-Country
    volumes:
      - /srv/geoip:/usr/share/GeoIP          # owned by 65532:65532, readable by the consumers
    read_only: true
    cap_drop: [ALL]
    security_opt: [no-new-privileges:true]
    mem_limit: 64m
    pids_limit: 64
```

```
# /etc/cron.d/geoipupdate
0 3 * * * root docker compose -f /opt/<stack>/compose.yml run --rm geoipupdate 2>&1 | logger -t geoipupdate
```

Databases written by the upstream image or a package belong to root: give the directory to 65532 once
(`chown -R 65532:65532 /srv/geoip`).

## How it is built and checked

- `upstream.env` pins the release and its commit; `fetch-upstream.sh` clones it into `./src`, checks the commit and
  stops when upstream's docker files or licenses changed (copies in `upstream/`).
- `test.yml` (every pull request and push): build, trivy (any HIGH / CRITICAL fails), not root, no shell, `--version`,
  a read-only run with throw-away credentials and no config file: it must reach MaxMind and be refused there, and the
  license key is neither in the command line nor in the log.
- `image.yml`: on `main` publishes the image with provenance attestation and SBOM, creates the git tag of a new
  release; weekly rebuild; Dependabot pull requests are merged when green (major updates are left for a person).
- `scan.yml`: daily trivy scan of `latest` (Security tab, red badge on a new CVE); `upstream.yml`: daily check for a
  new geoipupdate release (red badge, then the bump is done by hand).

New upstream release: read its notes, set `GEOIPUPDATE_VERSION`, `GEOIPUPDATE_COMMIT` and `REVISION=1` in
`upstream.env`, run `./fetch-upstream.sh`, add a CHANGELOG entry, push.

## License

The files of this repository: MIT ([LICENSE](LICENSE)). geoipupdate itself: Apache-2.0 or MIT, at your option
([upstream/LICENSE-APACHE](upstream/LICENSE-APACHE), [upstream/LICENSE-MIT](upstream/LICENSE-MIT)); both are in the
image under `/usr/share/doc/geoipupdate/`.
