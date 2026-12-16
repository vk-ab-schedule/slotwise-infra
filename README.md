# Инфраструктура SlotWise

[Стенд](https://slotwise.duckdns.org) · [Swagger](https://slotwise.duckdns.org/swagger-ui/index.html) · [GitHub Actions](https://github.com/vk-ab-schedule/slotwise-infra/actions)

Фронтенд и бэкенд публикуют образы в GHCR. [Workflow деплоя](.github/workflows/deploy.yml) проверяет подписи и запускает Ansible. На VPS через [Docker Compose](ansible/roles/slotwise/files/compose.yaml) работают Nginx со статикой React, Spring Boot и PostgreSQL 18.

## Первый запуск и повторный деплой

Выполните команды из корня репозитория через GitHub CLI.

```bash
infra=sprint/3
branch=sprint/3
gh workflow run deploy.yml --ref "$infra" -f source="$branch" -f component=all
gh run list --workflow deploy.yml --branch "$infra" --limit 3
```

`--ref` выбирает ветку инфраструктуры, `source` — ветку приложений (`main` или `sprint/*`). Для автодеплоя задайте одинаковый `INFRA_REF` во всех трёх репозиториях. Все ветки обновляют один стенд по очереди. Дождитесь публикации образов для последних коммитов этой ветки.

| `component` | Что обновится |
| --- | --- |
| `all` | Весь стенд. Используйте при первом запуске |
| `frontend` | Nginx со статикой React |
| `backend` | Spring Boot. Активные расчёты прервутся |
| `infrastructure` | Конфигурация с последними рабочими версиями образов |

## Подготовка VPS

Для нового сервера с Ubuntu 24.04 проверьте SSH-доступ, sudo и [инвентарь](ansible/inventories/stand/). Направьте домен на VPS и откройте TCP 22, 80 и 443.

```bash
export ANSIBLE_CONFIG="$PWD/ansible/ansible.cfg"
ansible-playbook ansible/playbooks/bootstrap.yml
```

В GitHub Environment `stand` задайте `DEPLOY_KEY`, `ADMIN_EMAIL`, `ADMIN_PASSWORD`, `DB_PASSWORD`, `POSTGRES_PASSWORD` и `SWAGGER_PASSWORD`. Для обоих пакетов GHCR выдайте `slotwise-infra` доступ Read в Manage Actions access.

## Если деплой упал

Проверьте логи GitHub Actions и контейнеров на VPS. В каталоге `/opt/slotwise` выполните `sudo docker compose ps` и `sudo docker compose logs --tail 100`.

При наличии `.pending` частичные обновления заблокированы. После исправления повторите `all` или [верните рабочие образы](ansible/playbooks/rollback.yml) из `releases/`. Откат не отменяет миграции Flyway. Перед ним проверьте совместимость схемы и резервную копию БД.
