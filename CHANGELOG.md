# Changelog

One entry per image release tag (`<geoipupdate-version>-sec[-r<n>]`, see upstream.env); the top one must match
upstream.env (checked by the checks workflow).

## 8.0.0-sec

2026-12-18

- First build: geoipupdate 8.0.0 (maxmind/geoipupdate, commit 07618e0) with Go 1.27.5 (Alpine 3.25, pinned by
  digest), static, on `gcr.io/distroless/static-debian13:nonroot` (pinned by digest), runs as 65532:65532. Upstream
  image 8.0.0: 37 HIGH / CRITICAL by trivy (20 Alpine 3.24.1 packages, 17 Go standard library).
- No entrypoint script and no sleep loop: the container runs geoipupdate once with the `GEOIPUPDATE_*` variables and
  exits; schedule it from outside. No config file in the image, so the variables alone configure it.
