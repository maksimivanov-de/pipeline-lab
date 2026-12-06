# Лабораторная работа — сквозной CI/CD-пайплайн

Репозиторий проекта — [maksimivanov-de/pipeline-lab](https://github.com/maksimivanov-de/pipeline-lab).

## Занятие 1

### Шаг 1. Локальные тесты

`pytest tests -v` на Python 3.12 успешно выполнил три теста. Проверены ответ главной страницы, версия приложения и эндпоинт `/health`.

### Шаг 2. Ruff и pytest в GitHub Actions

Workflow `ci` успешно завершился для коммита `1a14757` в ветке `main`. [Скриншот первого прогона](screenshots/lesson1-step02-ci.png)

### Шаг 3. Сборка Docker-образа

В прогоне `ci #3` для коммита `e0132a0` обе задачи завершились успешно. Задача `docker` запустилась после `lint-test`, а шаг `Build image` собрал образ. [Скриншот прогона](screenshots/lesson1-step03-docker-build.png) · [Прогон GitHub Actions](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47422665383)

### Шаг 4. Сканирование Trivy

В прогоне `ci #4` образ на базе `python:3.8-slim` успешно собрался, но Trivy обнаружил 9 уязвимостей уровня `CRITICAL`. Шаг сканирования вернул код `1`, и задача `docker` завершилась ошибкой. [Скриншот прогона](screenshots/lesson1-step04-trivy-failure.png) · [Журнал задачи docker](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47426367998/job/145367941236)

После перехода на `python:3.12-slim` в прогоне `ci #5` для коммита `6a77812` шаг `Scan image with Trivy` прошёл с тем же порогом `CRITICAL`. [Скриншот успешного прогона](screenshots/lesson1-step04-trivy-success.png) · [Прогон GitHub Actions](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47427179034)

### Шаг 5. Публикация образа в GHCR

В прогоне `ci #6` для коммита `e1b4e0a` шаг `Push image` завершился успешно. Образ `ghcr.io/maksimivanov-de/pipeline-lab` настроен на публикацию с двумя тегами, `latest` и полным SHA коммита. [Скриншот прогона](screenshots/lesson1-step05-ghcr-ci.png) · [Прогон GitHub Actions](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47428187110)

На странице пакета видны отметка `Public` и оба тега у одной версии образа — `latest` и `e1b4e0abc188178a0f44c9b5bee7d4a330db28c5`. [Скриншот пакета](screenshots/lesson1-step05-ghcr-package.png)

### Шаг 6. Artifactory перед деплоем

Локальный стенд JFrog Container Registry с PostgreSQL запущен. Оба контейнера прошли проверку готовности, а веб-интерфейс и проверка состояния на порту `8082` вернули HTTP 200.

Проверка конфигурации подтвердила принятие EULA и Base URL `http://localhost:8081`. Docker-репозиторий `docker-ghcr` указывает на `https://ghcr.io`. Виртуальный репозиторий `docker` вернул HTTP 200 для манифеста `pipeline-lab:latest`. В кэше `docker-ghcr-cache` есть список манифестов этой версии.

На Mac образ скачан через `localhost:8081/docker/maksimivanov-de/pipeline-lab:latest` с флагом `--platform linux/amd64`. Команда `docker image inspect` подтвердила локальный образ для `linux/amd64` с digest `sha256:b338cf0da7d253a314e739f6be69b28f3b498b0cf97b851f8a487007243818bf`.

### Шаг 7. Деплой

Контейнер `demo-app` запущен из образа Artifactory на платформе `linux/amd64`. В выводе `docker compose -f docker-compose.deploy.yml ps -a app` контейнер имеет статус `Up`, порт `8080` перенаправлен на `8000`.

```text
$ curl -fsS http://localhost:8080/health
{"status":"ok"}
$ curl -fsS http://localhost:8080/
{"service":"demo-app","version":"e1b4e0abc188178a0f44c9b5bee7d4a330db28c5"}
```

Версия в ответе приложения соответствует коммиту публикации образа в GHCR (`e1b4e0a`).

## Занятие 2

### Задание 1. Кэш pip и Docker-слоёв

Параметры шага `actions/setup-python@v5` в блоке `with`:

```yaml
cache: pip
cache-dependency-path: app/requirements-dev.txt
```

Параметры шага `docker/build-push-action@v6` в блоке `with`:

```yaml
load: true
cache-from: type=gha
cache-to: type=gha,mode=max
```

Образ загружается в локальный Docker на раннере, проверяется Trivy и публикуется отдельным шагом. Так в GHCR попадает проверенный образ без повторной сборки.

Первый прогон с кэшем (`ci #7`, коммит `39d00d1`) успешен. Задача `docker` заняла **1 мин 3 с**, весь прогон — **1 мин 20 с**. В журналах подтверждены сохранение кэша pip и экспорт Docker-слоёв в кэш GitHub Actions. [Скриншот первого прогона](screenshots/lesson2-task01-cache-first.png) · [Журнал задачи docker](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47657191345/job/146106302860)

Второй прогон (`ci #8`, коммит `e0ceac6`) тоже успешен. Задача `docker` заняла **35 с** — на **28 с (44%)** меньше. Весь прогон сократился с **1 мин 20 с** до **58 с**. Пустой коммит позволил повторить проверку с теми же файлами проекта. [Скриншот второго прогона](screenshots/lesson2-task01-cache-second.png)

Задача `docker` во втором прогоне завершилась быстрее, потому что Buildx взял готовые слои из кэша, включая слой с установленными зависимостями, а Trivy повторно использовал свою базу уязвимостей из кэша. [Журнал задачи docker](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47657679184/job/146107867879)

В `lint-test` журнал отдельно подтверждает попадание в кэш pip. [Журнал задачи lint-test](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47657679184/job/146107766494)

### Задание 2. Версия из Git-тега

```yaml
- name: Docker metadata
  id: meta
  uses: docker/metadata-action@v5
  with:
    images: ghcr.io/maksimivanov-de/pipeline-lab
    flavor: latest=false
    tags: |
      type=sha
      type=semver,pattern={{version}}
      type=raw,value=latest,enable=${{ github.ref == 'refs/heads/main' }}
```

Пуш Git-тега `v0.1.0` на коммите `01a5661` запустил успешный прогон `ci #10`. Сборка получила `APP_VERSION=0.1.0`. После Trivy CI опубликовал в GHCR теги `0.1.0` и `sha-01a5661`. Тег `latest` обновляется при пуше в `main` согласно пункту 2 инструкции. [Скриншот прогона](screenshots/lesson2-task02-release-ci.png) · [Журнал задачи docker](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47661600490/job/146120216226)

Compose запустил `demo-app` из образа `localhost:8081/docker/maksimivanov-de/pipeline-lab:0.1.0`. После запуска проверен ответ главной страницы:

```text
$ curl -fsS http://localhost:8080/
{"service":"demo-app","version":"0.1.0"}
```

На странице версий GHCR у релизного образа видны теги `0.1.0` и `sha-01a5661`. Тег `latest` отображается у отдельной сборки из `main`. [Скриншот списка тегов](screenshots/lesson2-task02-ghcr-tags.png)

### Задание 3. HIGH-находки Trivy

При `severity: CRITICAL,HIGH` Trivy обнаружил в базовом образе на Debian 13.8 **54 находки HIGH и 0 CRITICAL**. Сканирование завершилось с кодом 1, шаг публикации в GHCR был пропущен. [Журнал задачи docker](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47663195356/job/146125248975)

Большинство находок имеют статус `affected` и пустое поле `Fixed Version`: установленный пакет уязвим, а исправленной версии для этой ветки Debian пока нет. Поэтому обычным обновлением пакетов прямо сейчас можно устранить только те находки, для которых Trivy показывает доступную исправленную версию. [Описание статусов Trivy](https://trivy.dev/docs/latest/configuration/filtering/#by-status)

После включения `ignore-unfixed: true` остались **7 находок HIGH** по трём уникальным CVE. Статус `fixed` означает, что исправленная версия пакета уже выпущена. Во время проверки в образе стояли более ранние версии. [Журнал задачи docker](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47664119940/job/146128179216)

| CVE | Пакеты | Установленная версия | Исправленная версия |
| --- | --- | --- | --- |
| `CVE-2026-107494`, `CVE-2026-124709` | `libssl3t64`, `openssl`, `openssl-provider-legacy` | `3.5.9-1~deb13u1` | `3.5.10-1~deb13u1` |
| `CVE-2026-124851` | `libzstd1` | `1.5.7+dfsg-1` | `1.5.7+dfsg-1+deb13u1` |

Выбрали точечное обновление пакетов в `app/Dockerfile`, поскольку для всех оставшихся находок в Debian уже выпущены исправления. Фрагмент Dockerfile:

```dockerfile
RUN apt-get update \
    && apt-get install -y --no-install-recommends --only-upgrade \
        libssl3t64 \
        libzstd1 \
        openssl \
        openssl-provider-legacy \
    && rm -rf /var/lib/apt/lists/*
```

Локальная сборка для `linux/amd64` прошла. Команда `dpkg-query` внутри образа подтвердила установку всех четырёх исправленных версий из таблицы.

После обновления пакетов прогон для коммита `f955c0d` прошёл успешно. Trivy с настройками `severity: CRITICAL,HIGH` и `ignore-unfixed: true` показал **0 находок** для Debian 13.8. После сканирования CI опубликовал теги `latest` и `sha-f955c0d` с одинаковым digest. [Прогон CI](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47664792793) · [Журнал задачи docker](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47664792793/job/146130267778)

### Задание 4. Сломанный пайплайн

1. Лишний отступ шага Ruff делал YAML невалидным → шаг выровнен по соседним элементам списка `steps`. [Прогон с ошибкой YAML](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47697376638)
2. В имени Docker-репозитория были заглавные буквы → `DEMO-APP` заменено на `demo-app`. [Журнал ошибки сборки](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47698619821/job/146237311529)
3. GHCR отклонил анонимную публикацию с `403 Forbidden` → перед `Push image` добавлен вход в GHCR через `docker/login-action@v3` с `GITHUB_TOKEN`. [Журнал ошибки публикации](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47699119968/job/146238900856)

В итоговом прогоне учебного `broken.yml` для коммита `4e5609a` задачи `lint-test` и `docker` прошли за 51 секунду суммарного времени прогона. Учебный образ `ghcr.io/maksimivanov-de/demo-app` опубликован с тегами `latest` и полным SHA коммита. [Скриншот успешного прогона](screenshots/lesson2-task04-broken-ci-success.png) · [Журнал публикации](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47699715127/job/146240799370)

После проверки учебный workflow удалён коммитом `39e5c89`. В `origin/main` в каталоге workflows остался `ci.yml`. [Коммит удаления](https://github.com/maksimivanov-de/pipeline-lab/commit/39e5c895d8ce8535408d4c25325c94a9c4af02f6)

### Задание 5. Smoke-тест

Задача `smoke` в GitHub Actions:

```yaml
smoke:
  needs: docker
  runs-on: ubuntu-latest
  permissions:
    packages: read
  steps:
    - name: Login to GHCR
      uses: docker/login-action@v3
      with:
        registry: ghcr.io
        username: ${{ github.actor }}
        password: ${{ secrets.GITHUB_TOKEN }}

    - name: Run smoke test
      shell: bash
      env:
        IMAGE_TAGS: ${{ needs.docker.outputs.image-tags }}
        EXPECTED_VERSION: ${{ needs.docker.outputs.app-version }}
      run: |
        image=$(grep -E ':sha-[0-9a-f]+$' <<< "$IMAGE_TAGS")
        docker pull "$image"
        docker run -d --name smoke-app -p 127.0.0.1:8000:8000 "$image"
        trap 'docker rm -f smoke-app >/dev/null' EXIT

        health=$(curl -fsS --retry 10 --retry-all-errors --retry-delay 1 \
          --max-time 3 --retry-max-time 20 http://localhost:8000/health)
        printf '%s\n' "$health"
        jq -e '.status == "ok"' <<< "$health" >/dev/null

        response=$(curl -fsS --max-time 5 http://localhost:8000/)
        printf 'Expected version: %s\n%s\n' "$EXPECTED_VERSION" "$response"
        jq -e --arg expected "$EXPECTED_VERSION" '.version == $expected' \
          <<< "$response" >/dev/null
```

В первом прогоне все три задачи прошли. Задача `smoke` скачала образ с тегом `sha-8dc720c`, получила от `/health` ответ `{"status":"ok"}` и проверила полный SHA коммита в поле `version` ответа главной страницы. [Журнал первого smoke-теста](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47701053741/job/146245398018)

В проверочном прогоне для коммита `901e93c` задачи `lint-test` и `docker` прошли. В контейнере `smoke` маршрут `/health` намеренно возвращал HTTP 500. После повторных попыток `curl` завершился с кодом 22, и задача `smoke` упала. Временная замена обработчика выполнялась при запуске контейнера и не входила в опубликованный образ. [Скриншот красного прогона](screenshots/lesson2-task05-smoke-failure.png) · [Журнал проверки сбоя](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47702320346/job/146249217170)

В финальном прогоне для коммита `93f4d05` все три задачи прошли. Задача `smoke` скачала образ с тегом `sha-93f4d05`, получила `{"status":"ok"}` от `/health` и подтвердила ожидаемую версию `93f4d05f83ca08372b0bbe63ce28aa7acbb656a1` в ответе главной страницы. [Скриншот зелёного прогона](screenshots/lesson2-task05-smoke-success.jpg) · [Журнал финального smoke-теста](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47702871039/job/146250936838)

### Задание 6. Promotion из staging в release

Образ `pipeline-lab:latest` скачан через виртуальный репозиторий Artifactory. Для тега в staging использовали значение `APP_VERSION` из самого образа. В `docker-staging-local` успешно опубликован `pipeline-lab:93f4d05f83ca08372b0bbe63ce28aa7acbb656a1`. В выводе `docker pull` и `docker push` совпал digest манифеста `sha256:a102a6cca4b62f47b820577f3737d3ff1153171bd00ec947ba40a44bff4f17b2`.

Promotion выполнили командой `jf rt docker-promote --server-id=pipeline-lab --source-tag=93f4d05f83ca08372b0bbe63ce28aa7acbb656a1 --copy pipeline-lab docker-staging-local docker-release-local`.

```text
00:50:02 [🔵Info] Promoted image pipeline-lab to: docker-release-local repository.
00:50:02 [🔵Info] Searching artifacts...
00:50:02 [🔵Info] Found 11 artifacts.
```

Список файлов из `jf rt s` в каталоге `docker-release-local/pipeline-lab/93f4d05f83ca08372b0bbe63ce28aa7acbb656a1/`:

```text
sha256__30cf67d7101c07c55eef20970bc403fbde5f8600c2c4c38b4881a2da4fffb0b6
sha256__40748add9f4f6f944f334cbfc286590d6e93f60fb06f6ee7ffa1b894080ad861
sha256__72443080f4ae5113940e1e952f313f178df84fb1e1eeac52be0f8ce17d39933a
sha256__a2636d1fdf6b57c2a043d5bca42ced37cadf2548ca958148560803537540223e
sha256__d831b3a90bee5cfb09462d323347fbc15d39234e834a2f9b9e429cd0e83c4c8c
manifest.json
sha256__e3e428093f5e80791498526d73a46eabf0e69575dc10897cf47aa99120e41712
sha256__383d5dfa63d74165a909ffcd120e24f01a938cfbf397b837d1d041bcce4bb1da
sha256__286d8c291daa64125703b22c3d009462bcae0b630eaa16ad5b934502c4917233
sha256__3e013beb8232af1c1a80e2c9636e7b2da3603943cc1ec76616a41e6d36a1b34b
sha256__d84ca2ad16be00a2e2582609a11996143dc7a71d7b6e385333b6d82b3e38ba39
```

SHA-256 файла `manifest.json` в release совпал с digest, полученным при загрузке в staging.

**Чем promotion отличается от прямого push в release?** Promotion выполняется внутри Artifactory и копирует конкретный образ, уже прошедший проверку в staging. Совпадение digest подтверждает, что в release попал тот же артефакт. Раздельные репозитории позволяют выдавать CI права на загрузку в staging, а переход в release контролировать отдельно.

Обновлённый `docker-compose.deploy.yml`:

```yaml
services:
  app:
    image: localhost:8081/docker-release-local/pipeline-lab:93f4d05f83ca08372b0bbe63ce28aa7acbb656a1
    platform: linux/amd64
    container_name: demo-app
    ports:
      - "8080:8000"
    restart: unless-stopped
```

`docker compose -f docker-compose.deploy.yml ps app` подтвердил, что `demo-app` запущен из `docker-release-local`. После запуска проверены оба эндпоинта:

```text
$ curl -fsS http://localhost:8080/
{"service":"demo-app","version":"93f4d05f83ca08372b0bbe63ce28aa7acbb656a1"}
$ curl -fsS http://localhost:8080/health
{"status":"ok"}
```

### Задание 7. Откат

Предыдущая версия для отката — `93f4d05f83ca08372b0bbe63ce28aa7acbb656a1` в `docker-release-local`. В новой сборке `4904f2a854d6671d2d8d21fd4769db71f1040878` в ответе `/` появилось поле `message` со значением «Проверка отката». CI опубликовал образ с тегом `sha-4904f2a`, а smoke-тест подтвердил версию и показал новый ответ. Время CI — **59 секунд**, без учёта promotion и локального деплоя. [Прогон CI](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47708603476) · [Журнал smoke-теста](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47708603476/job/146269045278)

До отката `docker compose ps` подтвердил деплой образа `localhost:8081/docker-release-local/pipeline-lab:4904f2a854d6671d2d8d21fd4769db71f1040878`. Ответ приложения, с декодированными Unicode-символами:

```text
$ curl -fsS http://localhost:8080/
{"message":"Проверка отката","service":"demo-app","version":"4904f2a854d6671d2d8d21fd4769db71f1040878"}
```

Для отката вернули в `docker-compose.deploy.yml` строку:

```yaml
image: localhost:8081/docker-release-local/pipeline-lab:93f4d05f83ca08372b0bbe63ce28aa7acbb656a1
```

Команда отката и повторной проверки:

```bash
time (
  docker compose -f docker-compose.deploy.yml up -d --no-build --pull always app &&
  curl -fsS --retry 5 --retry-all-errors --retry-delay 1 http://localhost:8080/
)
```

Состояние после отката:

```text
{"service":"demo-app","version":"93f4d05f83ca08372b0bbe63ce28aa7acbb656a1"}
$ curl -fsS http://localhost:8080/health
{"status":"ok"}
```

Контейнер `demo-app` снова запущен из предыдущего образа в `docker-release-local`. Поле `message` исчезло из ответа.

1. **Сколько времени занял откат?** Переключение с проверкой ответа заняло **11,854 с**, примерно в пять раз меньше, чем один прогон CI новой версии (**59 с**). Время promotion и деплоя новой версии в 59 с не входит.
2. **Что изменилось бы при сборке на сервере?** Пришлось бы получить исходники прежней версии и заново скачать зависимости и собрать образ. Это удлинило бы восстановление, а изменения в базовом образе или зависимостях могли бы дать другой результат.
3. **Почему для отката используют фиксированный тег?** `latest` может указывать на другой образ после очередной публикации. Тег с SHA или версией позволяет выбрать известную сборку, если теги не перезаписываются. Digest идентифицирует конкретный образ независимо от тегов.

### Задание 8. Полный цикл релиза

Перед релизом прогон `main` для коммита `4904f2a` был зелёным. Пуш Git-тега `v1.0.0` на том же коммите запустил успешный прогон `ci #23`. В GHCR опубликованы теги `1.0.0` и `sha-4904f2a`. Манифест релизного образа имеет digest `sha256:faf61c3ba6a633b2066e891abf9e6a71ea09cafed655f5bb27cf14977f0f9688`. Контейнер в smoke-тесте вернул `{"status":"ok"}` от `/health` и версию `1.0.0` от `/`. [Прогон main](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47708603476) · [Прогон v1.0.0](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47710050162) · [Журнал smoke-теста](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47710050162/job/146273660607)

Проверка через `jf rt s` подтвердила наличие версии `1.0.0` в `docker-ghcr-cache`, `docker-staging-local` и `docker-release-local` (11 файлов в каждом). SHA-256 файла `manifest.json` во всех трёх репозиториях совпал с digest опубликованного образа.

Деплой выполнен из `localhost:8081/docker-release-local/pipeline-lab:1.0.0`. Compose показал `demo-app` в состоянии `Up` с пробросом `8080:8000`. После запуска проверены ответы:

```text
$ curl -fsS http://localhost:8080/health
{"status":"ok"}
$ curl -fsS http://localhost:8080/
{"message":"Проверка отката","service":"demo-app","version":"1.0.0"}
```

Значение `message` приведено с декодированными Unicode-символами.

Для демонстрации второго релиза в коммите `4d66d47` изменено поле `message` на `67`. Зелёные прогоны по `main` и `v1.0.1` собрали и опубликовали образ через CI. В релизном smoke-тесте `/health` вернул `{"status":"ok"}`, а `/` — `{"message":"67","service":"demo-app","version":"1.0.1"}`. В GHCR у `1.0.1` digest `sha256:1bb48fbc20f3b717eedb9f407299da5a2add4ac94e5c4fc388ce3a51c028528c`. [Прогон main](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47710780181) · [Прогон v1.0.1](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47711019526) · [Журнал smoke-теста](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47711019526/job/146276781435)

Перед финальным откатом `docker compose ps` подтвердил запуск `demo-app` из `localhost:8081/docker-release-local/pipeline-lab:1.0.1`. Проверка локального сервиса вернула `{"status":"ok"}` и `{"message":"67","service":"demo-app","version":"1.0.1"}`.

После возврата тега `1.0.0` контейнер пересоздан командой `docker compose -f docker-compose.deploy.yml up -d --no-build --pull always app`. Измеренное время — **11,814 с**, меньше минуты. Повторный запрос к приложению и независимая проверка показали:

```text
{"message":"Проверка отката","service":"demo-app","version":"1.0.0"}
{"status":"ok"}
```

После отката Compose использует `localhost:8081/docker-release-local/pipeline-lab:1.0.0`, контейнер `demo-app` в состоянии `Up`. В ответе `/` Unicode-символы приведены в декодированном виде.

Скриншоты чек-листа — [основной workflow](screenshots/lesson2-task08-workflows.jpg), [зелёный прогон main](screenshots/lesson2-task08-ci-main.jpg), [зелёный прогон v1.0.1](screenshots/lesson2-task08-ci-tag.jpg), [развёртывание 1.0.1 и замер отката до 1.0.0](screenshots/lesson2-task08-rollback.png), [опубликованный Compose-файл](screenshots/lesson2-task08-deploy.jpg) и [опубликованный `.trivyignore`](screenshots/lesson2-task08-trivyignore.jpg).

В корне репозитория опубликован `.trivyignore` с пояснением к заданию 3. Активных исключений в файле нет, поскольку найденные исправимые уязвимости устранили обновлением пакетов в `app/Dockerfile`. Итоговый Compose-файл прошёл проверку `docker compose config --quiet`. В коммите `a9a70bc` успешно прошли все три задания CI — `lint-test`, `docker` и `smoke`. [Прогон чек-листа](https://github.com/maksimivanov-de/pipeline-lab/actions/runs/47711837296)
