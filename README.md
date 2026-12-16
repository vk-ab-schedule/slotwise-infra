# SlotWise D4

Стенд Ubuntu 24.04 на 77.91.72.133. SSH доступен по ключам. Прямой вход root выключен. Для восстановления предусмотрена консоль провайдера.

## Структура

```text
ansible/
  ansible.cfg                       # пути к inventory и ролям, настройки SSH
  inventories/stand/
    hosts.ini                       # адрес VPS и пользователь по умолчанию
    known_hosts                     # публичный ключ хоста для CI
    group_vars/stand.yml            # параметры стенда и ссылки на переменные окружения
  playbooks/
    bootstrap.yml                   # первая подготовка VPS
    secure.yml                      # отдельно от обычного релиза
    deploy.yml                      # выбор компонентов, применение и проверки
    rollback.yml                    # возврат к успешной паре образов
    wipe.yml                        # ручная очистка стенда, по умолчанию просмотр
    smoke.yml                       # только внешние проверки
  tasks/validate_release.yml        # проверка параметров до изменения хоста
  roles/
    bootstrap/                      # пакеты Ubuntu и проверка JDK
    wipe/                           # остановка проекта и очистка по подтверждению
    hardening/                      # SSH, nftables, автоматический откат
    docker/                         # Docker Engine и Compose
    release/                        # выбор и история проверенных версий
    slotwise/                       # Compose, PostgreSQL, Spring Boot, загрузка образов
    nginx/                          # HTTP-01, HTTPS, SSE и продление сертификата
scripts/verify-release.sh           # верификация SHA, digest и подписи
tests/                              # локальные сценарии без VPS
.github/workflows/deploy.yml        # единая очередь релизов и конфигурации
```

## Подготовка VPS

Для запуска из корня репозитория нужен Ansible на управляющей машине. В CI используется ansible-core 2.19.5. На VPS нужны Ubuntu 24.04 x86-64 с systemd, Python 3, SSH, sudo без пароля и заранее созданные учётные записи с ключами. Перед запуском сверьте ED25519 хоста в `ansible/inventories/stand/known_hosts` с консолью провайдера и проверьте список AllowUsers в роли hardening.

```bash
export ANSIBLE_CONFIG="$PWD/ansible/ansible.cfg"
ansible-playbook ansible/playbooks/bootstrap.yml --private-key ~/.ssh/slotwise/e.v.aganin/e.v.aganin
```

Bootstrap устанавливает пакеты из `ansible/roles/bootstrap/defaults/main.yml`, проверяет защиту SSH и сети через secure.yml и устанавливает Docker через роль docker. На чистом хосте для проверки secure.yml нужны уже установленные nftables и sshd. Повторный запуск bootstrap допустим.

| Где | Зависимости |
| --- | --- |
| VPS | Docker Engine, Compose v2 от 2.30 с поддержкой raw env, nftables, fail2ban, OpenSSH, Python 3, python3-apt, sudo, iproute2, CA-сертификаты, curl, jq, htop |
| VPS для диагностики | OpenJDK 25 headless, отключается флагом `-e bootstrap_install_jdk=false` при установке |
| GitHub Actions | Temurin 25 и Gradle Wrapper для back, Node.js 22 и npm для front |
| Контейнеры | JRE 25 и Spring Boot, PostgreSQL 18, Nginx со статикой React, Certbot |

## Защита хоста

Для отдельной проверки и применения правил на подготовленном хосте выполните следующие команды.

```bash
export ANSIBLE_CONFIG="$PWD/ansible/ansible.cfg"
ansible-playbook ansible/playbooks/secure.yml --private-key ~/.ssh/slotwise/e.v.aganin/e.v.aganin --check
ansible-playbook ansible/playbooks/secure.yml --private-key ~/.ssh/slotwise/e.v.aganin/e.v.aganin
```

Правила действуют до Docker DNAT. На внешнем интерфейсе допускаются TCP 22, 80, 443, ответный трафик, ICMP и DHCP. При потере SSH таймер через три минуты восстанавливает прежние файлы и правила. После успешного повторного входа Ansible снимает таймер. При смене сетевого интерфейса обновите фильтр через консоль провайдера.

## Первый релиз

1. Создайте DNS A для slotwise.duckdns.org на 77.91.72.133. До выпуска сертификата проверьте DNS и доступность TCP 80 и 443 у провайдера. Для доступа по IP задайте PUBLIC_HOST равным IP. В этом режиме Certbot запрашивает короткий сертификат.
2. Создайте GitHub Environment stand, ограничьте деплой защищёнными ветками main и активного спринта. Включите проверку перед выдачей секретов. Ключ slotwise-deploy даёт полный sudo. Обновляйте его при смене доступа к CI.
3. В secrets окружения задайте SWAGGER_PASSWORD (отдельный случайный пароль из 24–64 символов A–Z, a–z, 0–9, _ или -), DEPLOY_KEY (приватный ключ slotwise-deploy), ADMIN_EMAIL (логин первого администратора, попадает в журнал приложения, для ACME не используется), ADMIN_PASSWORD (от 12 символов), POSTGRES_PASSWORD и DB_PASSWORD (два разных случайных значения от 20 символов). Для паролей используйте видимые ASCII без пробелов. Пароли PostgreSQL применяются при создании тома. При ротации синхронизируйте роли PostgreSQL и secrets.
4. После ревью доставьте deploy.yml в основную ветку main через принятый процесс релиза. GitHub регистрирует workflow_dispatch только при наличии файла в основной ветке. До первого полного релиза применение конфигурации пропускается.
5. Слейте CI приложений в sprint/3. Дождитесь публикации обоих образов из этой ветки. В настройках каждого пакета GHCR → Manage Actions access выдайте slotwise-infra роль Read. Для публикации приложения используют свои GITHUB_TOKEN.
6. В Actions → SlotWise D4 → Run workflow выберите версию infra с актуальным deploy.yml, component=all и source=sprint/3. Поля commit_sha и image_digest при ручном запуске оставьте пустыми. Подождите успешных проверок HTTPS, API и Swagger.
7. Подключите автоматические запросы релиза через GitHub App после первого успешного запуска.

## Независимые релизы

Каждое приложение после своего CI публикует образ в GHCR и подписывает происхождение через release.yml. В infra сборки нет. Один workflow обрабатывает запросы приложений, изменения конфигурации и ручные запуски в общей очереди slotwise-d4. Обычная публикация front обновляет сервис nginx со статикой, back обновляет backend. Compose получает --no-deps при частичном обновлении. Перезапуск Nginx может разорвать SSE, перезапуск Spring Boot прерывает активные расчёты.

| component | Действие |
| --- | --- |
| frontend | Скачать и обновить только nginx, сохранить digest backend |
| backend | Скачать и обновить только backend, сохранить digest nginx |
| all | Получить обе версии ветки, применить конфигурацию и запустить весь стенд |
| infrastructure | Применить настройки с последней успешной парой образов. Этот режим также включается на push изменений Ansible в main или активный спринт |

Входящие запросы содержат компонент, ветку, SHA и digest. Прежде чем подключаться к серверу, infra сверяет SHA с вершиной разрешённой ветки и digest с версионным тегом в GHCR (`sprint-3-<SHA12>` или `main-<SHA12>`). Плавающие теги `main` и `sprint-3` для деплоя не используются. Затем gh attestation verify проверяет репозиторий, release.yml, ветку и SHA. Устаревший запрос отклоняется. В ручном режиме версии определяются по тем же правилам. Сборка с произвольного адреса не принимается.

### Подключение GitHub App

Используйте выделенное приложение с разрешением Actions Read and write и стандартным Metadata Read. Webhook не нужен. Установите приложение только на slotwise-infra. Если у участника недостаточно прав, установку подтверждает владелец организации. Приватный ключ даёт права приложения, поэтому не передавайте его в чат и не сохраняйте в Git.

В slotwise-front и slotwise-back ограничьте окружение release ветками main и текущего спринта. Сначала добавьте в каждое такое окружение секрет DEPLOY_APP_PRIVATE_KEY с PEM, затем задайте переменную **репозитория** DEPLOY_APP_CLIENT_ID с Client ID. Каждый workflow получает короткоживущий токен, ограниченный Actions в infra. Без Client ID шаг dispatch пропускается, сборка и ручной релиз остаются доступны. Статус подачи запроса не подтверждает успех деплоя, проверяйте запуск в Actions репозитория infra.

При завершении спринта установите ACTIVE_SPRINT=paused во всех трёх репозиториях, дождитесь окончания текущих релизов и выпускайте main. Перед новым спринтом обновите разрешённые ветки в stand и обоих release, затем задайте одинаковый ACTIVE_SPRINT=sprint/N во всех трёх репозиториях. Значение по умолчанию sprint/3.

## Восстановление

После smoke-тестов пара digest записывается в /opt/slotwise/.env и releases/<ID>.env. История не содержит паролей. Если после начала обновления остался .pending, частичные деплои блокируются. Проверьте контейнеры, логи и миграции. Исправленную версию можно поставить через all.

Для ручного отката дождитесь освобождения очереди и приостановите автоматические релизы. Проверьте совместимость схемы Flyway и наличие резервной копии. Откат меняет пару образов с текущей конфигурацией, миграции и данные остаются. Выберите ID без расширения из /opt/slotwise/releases. На управляющей машине необходимы переменные из шага Deploy and smoke test, включая GHCR_USER и GHCR_TOKEN с правом чтения закрытых пакетов. Не передавайте секреты аргументами командной строки.

```bash
export ANSIBLE_CONFIG="$PWD/ansible/ansible.cfg"
ansible-playbook ansible/playbooks/rollback.yml --private-key ~/.ssh/slotwise/e.v.aganin/e.v.aganin \
  -e "rollback_id=$RELEASE_ID" -e accept_schema=true
```

## Проверка

```bash
ANSIBLE_CONFIG=ansible/ansible.cfg ansible-playbook ansible/playbooks/smoke.yml
ssh vk-ab-schedule 'sudo docker compose --project-directory /opt/slotwise ps'
ssh vk-ab-schedule 'systemctl list-timers slotwise-renew.timer'
curl -I https://slotwise.duckdns.org/
```

Проверка API ожидает 401 без сессии, внешний actuator должен возвращать 404. При ошибке проверьте журналы контейнеров, статус таймера и срок действия сертификата. Перед повторным развёртыванием прежних digest проверьте совместимость схемы Flyway. Не удаляйте том базы при смене версии.

## Swagger на стенде

Откройте https://slotwise.duckdns.org/swagger-ui/index.html и войдите под общей учётной записью `admin`. Пароль Swagger выдаётся команде отдельно. Он открывает интерфейс и спецификацию OpenAPI. Для защищённых запросов к API требуется сессия SlotWise и для изменяющих операций — CSRF-токен.

В окружении GitHub `stand` хранится `SWAGGER_PASSWORD`. Ansible на управляющей машине через OpenSSL создаёт солёный хеш SHA-512 crypt. На VPS в `/opt/slotwise/auth/swagger.htpasswd` записывается только хеш с именем пользователя. Nginx монтирует каталог только для чтения. При изменении состава команды смените секрет и повторите деплой. До успешного деплоя действует прежний пароль. Общий логин не позволяет различать разработчиков в журнале доступа.

Проверка smoke.yml без секрета ожидает 401 на адресах документации. С переменной окружения SWAGGER_PASSWORD она также проверяет успешный вход.

## Ручная очистка стенда

Для обычного обновления достаточно deploy.yml. Wipe прерывает расчёты и останавливает сайт. Запускайте его отдельно от деплоя под администратором из stand_admins. В GitHub Actions запуск очистки отсутствует. По умолчанию выполняется только просмотр.

```bash
export ANSIBLE_CONFIG="$PWD/ansible/ansible.cfg"
ansible-playbook ansible/playbooks/wipe.yml --private-key ~/.ssh/slotwise/e.v.aganin/e.v.aganin --check
```

| wipe_mode | Результат |
| --- | --- |
| preview | Выводит IP, контейнеры, том базы и наличие каталога проекта |
| app | Убирает контейнеры, сети Compose, конфигурацию, файлы паролей и юниты продления TLS. Сохраняет базу и сертификаты для повторного deploy.yml |
| purge | Дополнительно удаляет том slotwise_database с данными и сессиями, а также весь /opt/slotwise с ключами TLS. Действие необратимо |

Для удаления добавьте к команде вместо `--check` два параметра `-e wipe_mode=РЕЖИМ -e wipe_confirm=РЕЖИМ@IP`. Укажите одинаковый режим и фактический IP из просмотра. Перед purge сохраните проверенную копию базы вне VPS. После app для восстановления нужны прежние пароли БД. До повторного деплоя автоматическое продление сертификатов остановлено.

Оба режима сохраняют Docker, образы, системные пакеты, пользователей, SSH, firewall, секреты GitHub и файлы в WSL.
