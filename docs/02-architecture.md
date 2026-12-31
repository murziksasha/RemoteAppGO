# 02. Архитектура

## Общая схема

```mermaid
flowchart LR
    subgraph Dev["Машина разработчика (Windows 11)"]
        REPO["RemoteAppGO repo<br/>patches/ branding/ scripts/ server/"]
        UP["upstream/ (gitignored)<br/>чистый RustDesk, тег 1.5.5"]
        BUILD["scripts: fetch → apply patches →<br/>inject branding + .env → build → sign"]
        ART["Артефакты:<br/>RemoteAppGO.exe / .msi<br/>(позже Quick Support)"]
        REPO --> BUILD
        UP --> BUILD
        BUILD --> ART
    end

    subgraph VPS["VPS: белый IPv4 + домен rd.example.com"]
        HBBS["hbbs<br/>ID / сигнальный сервер"]
        HBBR["hbbr<br/>ретранслятор"]
        API["API-сервер + веб-панель<br/>(опционально)"]
        NGX["Nginx / HTTPS"]
        NGX --> API
    end

    ART -->|"вшиты домен и публичный ключ"| A["ПК A (управляемый)"]
    ART --> B["ПК B (управляющий)"]
    A -->|"регистрация ID, heartbeat<br/>UDP/TCP 21116"| HBBS
    B -->|"запрос соединения"| HBBS
    A -.->|"прямое соединение, если NAT позволяет"| B
    A -->|"если прямое невозможно: ретрансляция TCP 21117"| HBBR
    HBBR --> B
    A -.->|"адресная книга, вход (опц.)"| NGX
```

## Компоненты

| Компонент | Роль | Где живёт |
|-----------|------|-----------|
| hbbs | Регистрация ID, heartbeat, помощь в установлении соединения, проверка типа NAT | VPS, Docker |
| hbbr | Ретрансляция трафика, когда прямое соединение невозможно (например, симметричный NAT) | VPS, Docker |
| API-сервер (опционально) | Учётные записи, адресная книга, веб-клиент, OIDC | VPS, Docker, за Nginx |
| Клиент RemoteAppGO | Брендированная сборка RustDesk с вшитыми доменом и публичным ключом | ПК пользователей |
| Quick Support (позже) | Клиент только для входящих подключений | ПК тех, кому помогают |
| Репозиторий-обёртка | Патчи, брендинг, скрипты, документация | GitHub + машина разработчика |

## Поток сборки

1. `scripts/` получает чистый upstream по закреплённому тегу в `upstream/`.
2. Применяются патчи из `patches/` в заданном порядке.
3. Накладываются ассеты из `branding/`.
4. Подставляются значения из `.env` (домен, публичный ключ, API-адрес).
5. Сборка, затем подпись (когда будет сертификат), затем проверки из [09-testing-and-release-checklist.md](09-testing-and-release-checklist.md).

Подробно: [04-repo-structure-and-patching.md](04-repo-structure-and-patching.md), [06-build-windows.md](06-build-windows.md).

## Ключевые архитектурные решения

- Домен, а не IP, вшивается в клиент: при переезде сервера достаточно поменять DNS.
- Сервер поднимается раньше клиента: клиенту нужны домен и публичный ключ сервера.
- Upstream закреплён тегом, обновляется планово (см. [08-updates-and-maintenance.md](08-updates-and-maintenance.md)).
- Решения фиксируются в [history/decisions/](history/decisions/).
