[English](README.md) | **Українська** | [Русский](README.ru.md)

# geoipupdate-rebuild

[![image](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/image.yml/badge.svg)](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/image.yml)
[![image scan](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/scan.yml/badge.svg)](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/scan.yml)
[![checks](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/checks.yml/badge.svg)](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/checks.yml)
[![upstream](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/upstream.yml/badge.svg)](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/upstream.yml)
[![license](https://img.shields.io/github/license/extoor/geoipupdate-rebuild)](LICENSE)

[geoipupdate](https://github.com/maxmind/geoipupdate) (завантажує й оновлює бази MaxMind GeoIP2 / GeoLite2),
зібраний з релізу upstream без відомих вразливостей HIGH / CRITICAL, без shell, від непривілейованого користувача.

Образ: `ghcr.io/extoor/geoipupdate-rebuild`, linux/amd64 і linux/arm64.

## Навіщо

Образ upstream 8.0.0 має 37 знахідок HIGH / CRITICAL (trivy): пакети Alpine і бінарник, зібраний старішим Go.
Крім того, він працює від root і тримає цикл shell між оновленнями.

## Чим відрізняється від upstream

| | upstream | цей образ |
|---|---|---|
| Збірка | `alpine:3` (не закріплений) | поточний Go і `distroless/static-debian13:nonroot`, обидва закріплені за digest (Dependabot) |
| Користувач | root | 65532:65532, працює з root-файловою системою лише для читання |
| Shell, пакетний менеджер | є (і `jq`) | немає |
| Запуск | скрипт entrypoint, оновлення кожні `GEOIPUPDATE_FREQUENCY` годин у циклі | одне оновлення й вихід: розклад ззовні (cron, systemd timer, CronJob) |
| Налаштування | `GEOIPUPDATE_*` (скрипт їх перевіряє) | `GEOIPUPDATE_*` читає сам geoipupdate; файлу конфігурації в образі немає |
| Health check | `healthcheck.sh` | немає (контейнер не лишається запущеним); результат показує код виходу |
| Дані | `VOLUME /usr/share/GeoIP` | `/usr/share/GeoIP` належить 65532, без `VOLUME` |

Змінні: `GEOIPUPDATE_ACCOUNT_ID`, `GEOIPUPDATE_LICENSE_KEY` (або їхні форми `_FILE`), `GEOIPUPDATE_EDITION_IDS`
(через пробіл), необов'язкові `GEOIPUPDATE_DB_DIR` (типово `/usr/share/GeoIP`), `GEOIPUPDATE_VERBOSE`,
`GEOIPUPDATE_RETRY_FOR`, `GEOIPUPDATE_PROXY`, … ([документація upstream](https://github.com/maxmind/geoipupdate/blob/main/doc/docker.md)).

Пастка з файлом конфігурації: пакети дистрибутивів ставлять `/etc/GeoIP.conf` з `YOUR_ACCOUNT_ID_HERE`; якщо цей файл
існує, geoipupdate читає його раніше за змінні й зупиняється з `invalid account ID format`. У цьому образі такого файлу
немає. У 8.0.0 також не задавайте порожній `GEOIPUPDATE_*_FILE` поруч зі звичайною змінною (та сама помилка).

## Теги

- `<version>-sec` (напр. `8.0.0-sec`), `<version>-sec-r<n>` для перезбірки тієї ж версії upstream зі змінами тут
  (див. [CHANGELOG.md](CHANGELOG.md)); закріплюйте разом із digest;
- `latest` і `sha-<commit>` з `main`; `weekly-<date>` з щотижневої перезбірки (поточні базові образи).

## Використання (docker compose, запуск з cron)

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

Бази, записані образом upstream або пакетом, належать root: один раз віддайте каталог 65532
(`chown -R 65532:65532 /srv/geoip`).

## Як збирається і перевіряється

- `upstream.env` закріплює реліз і його коміт; `fetch-upstream.sh` клонує його в `./src`, перевіряє коміт і зупиняється,
  якщо змінилися docker-файли або ліцензії upstream (копії в `upstream/`).
- `test.yml` (кожен pull request і push): збірка, trivy (будь-яка HIGH / CRITICAL — помилка), не root, без shell,
  `--version`, запуск лише для читання з одноразовими обліковими даними без файлу конфігурації: він має дійти до MaxMind і
  отримати там відмову, а ключ ліцензії не має бути ні в командному рядку, ні в лозі.
- `image.yml`: на `main` публікує образ з атестацією походження і SBOM, створює git-тег нового релізу; щотижнева
  перезбірка; pull requests від Dependabot зливаються, коли зелені (мажорні оновлення лишаються людині).
- `scan.yml`: щоденне сканування `latest` trivy (вкладка Security, червоний бейдж при новій CVE); `upstream.yml`:
  щоденна перевірка нового релізу geoipupdate (червоний бейдж, далі оновлення вручну).

Новий реліз upstream: прочитайте його нотатки, задайте `GEOIPUPDATE_VERSION`, `GEOIPUPDATE_COMMIT` і `REVISION=1` в
`upstream.env`, запустіть `./fetch-upstream.sh`, додайте запис у CHANGELOG, push.

## Ліцензія

Файли цього репозиторію: MIT ([LICENSE](LICENSE)). Сам geoipupdate: Apache-2.0 або MIT на ваш вибір
([upstream/LICENSE-APACHE](upstream/LICENSE-APACHE), [upstream/LICENSE-MIT](upstream/LICENSE-MIT)); обидві є в
образі в `/usr/share/doc/geoipupdate/`.
