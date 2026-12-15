# SlotWise D4

Стенд Ubuntu 24.04 на 77.91.72.133. SSH доступен по ключам. Прямой вход root выключен. Для восстановления предусмотрена консоль провайдера.

## Защита хоста

Плейбук рассчитан на существующие учётки и ключи команды, активный jail sshd в fail2ban, nftables и один публичный интерфейс. Перед подключением сверьте ED25519 хоста в files/known_hosts с консолью провайдера. Команды запускаются из корня репозитория.

```bash
ansible-playbook -i inventory.ini secure.yml --private-key ~/.ssh/slotwise/e.v.aganin/e.v.aganin --check
ansible-playbook -i inventory.ini secure.yml --private-key ~/.ssh/slotwise/e.v.aganin/e.v.aganin
```

Правила действуют до Docker DNAT. На внешнем интерфейсе допускаются TCP 22, 80, 443, ответный трафик, ICMP и DHCP. При потере SSH таймер через три минуты восстанавливает прежние файлы и правила. После успешного повторного входа Ansible снимает таймер. При смене сетевого интерфейса обновите фильтр через консоль провайдера.

## Первый релиз

1. Создайте DNS A для slotwise.duckdns.org на 77.91.72.133. До выпуска сертификата проверьте DNS и доступность TCP 80 и 443 у провайдера. Для доступа по IP задайте PUBLIC_HOST равным IP. В этом режиме Certbot запрашивает короткий сертификат.
2. Создайте GitHub Environment stand, ограничьте деплой защищёнными ветками main и активного спринта. Включите проверку перед выдачей секретов. Ключ slotwise-deploy даёт полный sudo. Обновляйте его при смене доступа к CI.
3. В secrets окружения задайте DEPLOY_KEY (приватный ключ slotwise-deploy), ADMIN_EMAIL (также контакт ACME), ADMIN_PASSWORD (от 12 символов), POSTGRES_PASSWORD и DB_PASSWORD (два разных случайных значения от 20 символов). Для паролей используйте видимые ASCII без пробелов. Пароли PostgreSQL применяются при создании тома. При ротации синхронизируйте роли PostgreSQL и secrets.
4. Разрешите Actions публиковать пакеты GHCR и читать оба пакета из slotwise-infra. Workflow использует GITHUB_TOKEN. Для уже созданных пакетов проверьте Manage Actions access.
5. После добавления workflow в main откройте Actions → SlotWise D4 → Run workflow и выберите source main или sprint/3. Переменная репозитория ACTIVE_SPRINT задаёт активную ветку, значение по умолчанию sprint/3. Для паузы спринтовых релизов задайте paused и запускайте main. Для автоматического запуска из CI приложений поддерживается repository_dispatch с event_type slotwise-release и client_payload.source. Отправитель настраивается в исходных репозиториях.

Сборки back и front выполняются параллельно из одной выбранной ветки двух публичных репозиториев. Для каждой сборки используется SHA исходного коммита, на VPS передаётся пара digest. Релизы идут последовательно. Рабочий каталог на сервере /opt/slotwise. PostgreSQL 18 хранит данные в томе slotwise_database. Одна реплика Spring Boot выполняет один расчёт. При перезапуске приложения активные расчёты прерываются.

## Проверка

```bash
ssh vk-ab-schedule 'sudo docker compose --project-directory /opt/slotwise ps'
ssh vk-ab-schedule 'systemctl list-timers slotwise-renew.timer'
curl -I https://slotwise.duckdns.org/
```

Проверка API ожидает 401 без сессии, внешний actuator должен возвращать 404. При ошибке проверьте журналы контейнеров, статус таймера и срок действия сертификата. Перед повторным развёртыванием прежних digest проверьте совместимость схемы Flyway. Не удаляйте том базы при смене версии.
