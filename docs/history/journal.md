# Журнал проекта RemoteAppGO

Новые записи сверху.

## 2026-12-31 — Скрипты и тесты домашнего сервера

- Что изменено: добавлены `scripts/server/` (установка, файрвол, питание, проверка, резервное копирование, удаление), тесты Pester и настройки PSScriptAnalyzer в `tests/`. Обновлены инструкция 11, описания папок, дорожная карта и источники.
- Закреплены rustdesk-server 1.1.16 и WinSW 2.15.0 с проверкой SHA256. Файлы в репозиторий не включены.
- Папка `scripts/server/` самодостаточна и может переноситься с SashaDesktopPC на отдельный серверный ноутбук.
- Проверки: в PowerShell 7.7.1 на Linux прошли 69 тестов Pester; PSScriptAnalyzer с проектными настройками не выдал предупреждений и ошибок. Из настоящего архива rustdesk-server извлечены только hbbs и hbbr.
- Не проверено: Windows PowerShell 5.1 и фактическая установка служб, прав доступа, файрвола и питания на Windows.


## 2026-12-31 — Уточнено: серверный ноутбук отделён от ПК разработки

- Что изменено: в инструкцию 11 добавлены способы переноса скриптов на ноутбук и проверка с SashaDesktopPC. Уточнены README, AGENTS.md, архитектура, документы 03, 06 и 10.
- Зачем: владелец сообщил, что серверный ноутбук — отдельная машина; репозиторий находится на SashaDesktopPC.
- Решения: [ADR 0008](decisions/0008-separate-server-laptop.md).

## 2026-12-31 — Подготовлена инструкция установки домашнего сервера

- Что изменено: добавлена `docs/11-stage1-home-server-runbook.md`, обновлены `docs/03-server-setup.md`, `docs/10-roadmap.md`, `AGENTS.md` и `.env.example`.
- Зачем: выполнять дорожную карту последовательно; сначала домашний сервер и Tailscale.
- Решения: [ADR 0007](decisions/0007-winsw-service-wrapper.md) — WinSW вместо NSSM.

## 2026-12-31 — Домашний сервер через mesh VPN

- Что изменено: учтены ответы владельца: бренд RemoteAppGO; сервер на домашнем ноутбуке с Windows 11 за Keenetic; провайдер Tenet с серым IP; подключение через mesh VPN; клиенты только на собственных устройствах. Рекомендован Tailscale, ZeroTier оставлен альтернативой.
- Затронутые файлы: `README.md`, `AGENTS.md`, `LICENSE-NOTICE.md`, `.env.example`, `docs/00`–`docs/05`, `docs/08`–`docs/10`, `docs/sources.md`, `server/README.md`, `branding/README.md`, решения и статус дорожной карты.
- Зачем: KeenDNS не передаёт порты RustDesk, а белый IP и VPS владелец пока не планирует.
- Решения: [ADR 0005](decisions/0005-home-laptop-server-mesh-vpn.md), [ADR 0006](decisions/0006-tailscale-default-mesh-vpn.md).
- Проверки: тарифы и документация Tailscale, ZeroTier, RustDesk, Microsoft и Docker сверены 2026-12-31; см. [../sources.md](../sources.md). Практический запуск на ноутбуке ещё не выполнялся.
- Код: ещё не писался.

## 2026-12-31 — Проект инициализирован

- Что изменено: создан каркас репозитория RemoteAppGO (ветка `main`): `README.md`, `AGENTS.md`, `LICENSE` (текст AGPL-3.0), `LICENSE-NOTICE.md`, `.gitignore`, `.env.example`, документация `docs/00`–`docs/10`, `docs/sources.md`, папка истории `docs/history/`, папки-каркасы `patches/`, `branding/`, `scripts/`, `server/`, `tests/` с описаниями.
- Зачем: начать проект по принципу «сначала документация, потом код, потом тестирование» для личного брендированного решения удалённого доступа на базе RustDesk.
- Решения: [ADR 0001](decisions/0001-documentation-first.md), [ADR 0002](decisions/0002-wrapper-repo-upstream-pinned.md), [ADR 0003](decisions/0003-project-history-folder.md), [ADR 0004](decisions/0004-base-upstream-tag-1.5.5.md).
- Проверки: ключевые утверждения исходного плана сверены с GitHub и официальными источниками, результат в [../sources.md](../sources.md). Уточнение: `-k _` важен прежде всего для hbbr. Исходники RustDesk в репозиторий не добавлялись.
- Код: ещё не писался.

## 2026-12-31 — Добавлен .gitattributes
- Нормализация переводов строк: LF для всех текстовых файлов, CRLF для `.ps1`, `.bat`, `.cmd`; бинарные ассеты помечены как binary.
- Причина: разработка на Windows, чтобы `core.autocrlf` не показывал файлы изменёнными.
