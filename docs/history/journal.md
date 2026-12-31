# Журнал проекта RemoteAppGO

Новые записи сверху.

## 2026-12-31 — Проект инициализирован

- Что изменено: создан каркас репозитория RemoteAppGO (ветка `main`): `README.md`, `AGENTS.md`, `LICENSE` (текст AGPL-3.0), `LICENSE-NOTICE.md`, `.gitignore`, `.env.example`, документация `docs/00`–`docs/10`, `docs/sources.md`, папка истории `docs/history/`, папки-каркасы `patches/`, `branding/`, `scripts/`, `server/`, `tests/` с описаниями.
- Зачем: начать проект по принципу «сначала документация, потом код, потом тестирование» для личного брендированного решения удалённого доступа на базе RustDesk.
- Решения: [ADR 0001](decisions/0001-documentation-first.md), [ADR 0002](decisions/0002-wrapper-repo-upstream-pinned.md), [ADR 0003](decisions/0003-project-history-folder.md), [ADR 0004](decisions/0004-base-upstream-tag-1.5.5.md).
- Проверки: ключевые утверждения исходного плана сверены с GitHub и официальными источниками, результат в [../sources.md](../sources.md). Уточнение: `-k _` важен прежде всего для hbbr. Исходники RustDesk в репозиторий не добавлялись.
- Код: ещё не писался.

## 2026-12-31 — Добавлен .gitattributes
- Нормализация переводов строк: LF для всех текстовых файлов, CRLF для `.ps1`, `.bat`, `.cmd`; бинарные ассеты помечены как binary.
- Причина: разработка на Windows, чтобы `core.autocrlf` не показывал файлы изменёнными.
