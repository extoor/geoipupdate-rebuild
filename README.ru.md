[English](README.md) | [Українська](README.uk.md) | **Русский**

# geoipupdate-rebuild

[![image](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/image.yml/badge.svg)](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/image.yml)
[![image scan](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/scan.yml/badge.svg)](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/scan.yml)
[![checks](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/checks.yml/badge.svg)](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/checks.yml)
[![upstream](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/upstream.yml/badge.svg)](https://github.com/extoor/geoipupdate-rebuild/actions/workflows/upstream.yml)
[![license](https://img.shields.io/github/license/extoor/geoipupdate-rebuild)](LICENSE)

[geoipupdate](https://github.com/maxmind/geoipupdate) (скачивает и обновляет базы MaxMind GeoIP2 / GeoLite2),
собранный из релиза upstream без известных уязвимостей HIGH / CRITICAL, без shell, от непривилегированного пользователя.

Образ: `ghcr.io/extoor/geoipupdate-rebuild`, linux/amd64 и linux/arm64.

## Зачем

В образе upstream 8.0.0 37 находок HIGH / CRITICAL (trivy): пакеты Alpine и бинарник, собранный более старым Go.
Кроме того, он работает от root и держит цикл shell между обновлениями.

## Чем отличается от upstream

| | upstream | этот образ |
|---|---|---|
| Сборка | `alpine:3` (не закреплён) | текущий Go и `distroless/static-debian13:nonroot`, оба закреплены по digest (Dependabot) |
| Пользователь | root | 65532:65532, работает с корневой файловой системой только для чтения |
| Shell, пакетный менеджер | есть (и `jq`) | нет |
| Запуск | скрипт entrypoint, обновление каждые `GEOIPUPDATE_FREQUENCY` часов в цикле | одно обновление и выход: расписание снаружи (cron, systemd timer, CronJob) |
| Настройки | `GEOIPUPDATE_*` (скрипт их проверяет) | `GEOIPUPDATE_*` читает сам geoipupdate; файла конфигурации в образе нет |
| Health check | `healthcheck.sh` | нет (контейнер не остаётся запущенным); результат показывает код выхода |
| Данные | `VOLUME /usr/share/GeoIP` | `/usr/share/GeoIP` принадлежит 65532, без `VOLUME` |

Переменные: `GEOIPUPDATE_ACCOUNT_ID`, `GEOIPUPDATE_LICENSE_KEY` (или их формы `_FILE`), `GEOIPUPDATE_EDITION_IDS`
(через пробел), необязательные `GEOIPUPDATE_DB_DIR` (по умолчанию `/usr/share/GeoIP`), `GEOIPUPDATE_VERBOSE`,
`GEOIPUPDATE_RETRY_FOR`, `GEOIPUPDATE_PROXY`, … ([документация upstream](https://github.com/maxmind/geoipupdate/blob/main/doc/docker.md)).

Ловушка с файлом конфигурации: пакеты дистрибутивов ставят `/etc/GeoIP.conf` с `YOUR_ACCOUNT_ID_HERE`; если этот файл
есть, geoipupdate читает его раньше переменных и останавливается с `invalid account ID format`. В этом образе такого
файла нет. В 8.0.0 также не задавайте пустой `GEOIPUPDATE_*_FILE` рядом с обычной переменной (та же ошибка).

## Теги

- `<version>-sec` (напр. `8.0.0-sec`), `<version>-sec-r<n>` для пересборки той же версии upstream с изменениями здесь
  (см. [CHANGELOG.md](CHANGELOG.md)); закрепляйте вместе с digest;
- `latest` и `sha-<commit>` из `main`; `weekly-<date>` из еженедельной пересборки (текущие базовые образы).

## Использование (docker compose, запуск из cron)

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

Базы, записанные образом upstream или пакетом, принадлежат root: один раз отдайте каталог 65532
(`chown -R 65532:65532 /srv/geoip`).

## Как собирается и проверяется

- `upstream.env` закрепляет релиз и его коммит; `fetch-upstream.sh` клонирует его в `./src`, проверяет коммит и
  останавливается, если изменились docker-файлы или лицензии upstream (копии в `upstream/`).
- `test.yml` (каждый pull request и push): сборка, trivy (любая HIGH / CRITICAL — ошибка), не root, без shell,
  `--version`, запуск только для чтения с одноразовыми учётными данными без файла конфигурации: он должен дойти до MaxMind
  и получить там отказ, а ключ лицензии не должен быть ни в командной строке, ни в логе.
- `image.yml`: на `main` публикует образ с аттестацией происхождения и SBOM, создаёт git-тег нового релиза;
  еженедельная пересборка; pull requests от Dependabot сливаются, когда зелёные (мажорные обновления оставляются
  человеку).
- `scan.yml`: ежедневное сканирование `latest` trivy (вкладка Security, красный бейдж при новой CVE); `upstream.yml`:
  ежедневная проверка нового релиза geoipupdate (красный бейдж, дальше обновление вручную).

Новый релиз upstream: прочитайте его заметки, задайте `GEOIPUPDATE_VERSION`, `GEOIPUPDATE_COMMIT` и `REVISION=1` в
`upstream.env`, запустите `./fetch-upstream.sh`, добавьте запись в CHANGELOG, push.

## Лицензия

Файлы этого репозитория: MIT ([LICENSE](LICENSE)). Сам geoipupdate: Apache-2.0 или MIT на выбор
([upstream/LICENSE-APACHE](upstream/LICENSE-APACHE), [upstream/LICENSE-MIT](upstream/LICENSE-MIT)); обе лежат в
образе в `/usr/share/doc/geoipupdate/`.
