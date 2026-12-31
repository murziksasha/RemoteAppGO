# Источники и статус проверки утверждений

Дата проверки: **2026-12-31**. Обозначения: ✅ проверено, 🟡 частично / с уточнением, ❓ не подтверждено.

## Сводная таблица

| # | Утверждение из исходного плана | Статус | Источник | Комментарий |
|---|--------------------------------|--------|----------|-------------|
| 1 | Актуальная стабильная база RustDesk на декабрь 2026 — 1.5.5 | ✅ | https://github.com/rustdesk/rustdesk/releases | Релиз 1.5.5 опубликован 2026-12-08; есть prerelease nightly от 2026-12-13 |
| 2 | RustDesk под AGPL-3.0 | ✅ | https://github.com/rustdesk/rustdesk (метаданные, файл `LICENCE` в теге 1.5.5) | |
| 3 | RustDesk server под AGPL-3.0 | ✅ | https://github.com/rustdesk/rustdesk-server | |
| 4 | Стек: ядро Rust + интерфейс Flutter; Sciter устарел | 🟡 | AGENTS.md тега 1.5.5 | В AGENTS.md тега 1.5.5 указано: `src/ui/` — legacy Sciter UI (deprecated), `flutter/` — текущий UI |
| 5 | VenimK/DVForge существует: локальный Python-интерфейс на 127.0.0.1:8765, без облака и pip-зависимостей, Windows/macOS/WSL2 | ✅ | https://github.com/VenimK/DVForge | Не архивирован, GPL-3.0. Бейдж README — RustDesk 1.5.1, но есть `patches/hidecm-1.5.5.diff` |
| 6 | DVForge: установка VS Build Tools ~4–6 ГБ | ❓ | — | Не проверялось |
| 7 | bryangerlach/rdgen — генератор клиентов через GitHub Actions | ✅ | https://github.com/bryangerlach/rdgen | GPL-3.0; вшивает сервер, ключ, имя, иконку, тему, настройки; постоянный пароль описан в README |
| 8 | rdgen-cli от AlekseyLapunov работает с JSON-конфигами | ✅ | https://github.com/AlekseyLapunov/rdgen-cli | MIT, релиз v0.2.0 |
| 9 | Форк wztx/rustdesk-client | ✅ | https://github.com/wztx/rustdesk-client | Существует, GPL-3.0; родство с rdgen по описанию («custom client generator for rustdesk») |
| 10 | Gecka-Apps/Gecka-Desk — чистый репозиторий с нетронутым upstream и сборкой Quick Support | 🟡 | https://github.com/Gecka-Apps/Gecka-Desk | Quick Support (только входящие, ID + одноразовый пароль) подтверждён. Но репозиторий содержит дерево исходников RustDesk; брендинг накладывается `customize/apply.sh` при сборке |
| 11 | lejianwen/rustdesk-api — API, веб-админка, веб-клиент (+ v2 preview), OIDC | ✅ | https://github.com/lejianwen/rustdesk-api | Не архивирован; последний релиз v2.7 (2025-09-28), последний push 2025-09-29; лицензия MIT; порт 21114; SQLite по умолчанию |
| 12 | sctgdesk-api-server архивирован 10 ноября 2026 | ✅ | https://github.com/sctg-development/sctgdesk-api-server | `archived: true`, последний push 2026-11-10; README: проект не поддерживается, развитие в sctgdesk-server. «Не был готов к проду» — ❓ |
| 13 | SamuelRioTz/remotedisplay — свежие заметки (ноябрь 2026) о сборке под Windows и macOS | 🟡 | https://github.com/SamuelRioTz/remotedisplay/blob/main/tools/README.md | Заметки с описанными проблемами Windows-сборки есть; последний push 2026-10-11, в тексте дата 2026-09-23; «ноябрь 2026» не подтверждено |
| 14 | Грабли: MSVC вместо gnullvm, vcpkg x64-windows-static, LLVM, llvm-mingw в PATH, vcvars64 + VSCMD_SKIP_SENDTELEMETRY, fvm Flutter 3.24.5, frb_codegen 1.80.1, hwcodec | 🟡 | tools/README.md remotedisplay | Всё это описано в заметках; на нашей машине не воспроизводилось |
| 15 | Версии тулчейна для 1.5.5 | ✅ | https://github.com/rustdesk/rustdesk/blob/1.5.5/.github/workflows/flutter-build.yml | Flutter 3.24.5 (Windows arm64 — 3.44.9), LLVM 15.0.6. LLVM 18 из remotedisplay — для их базы 1.4.9 |
| 16 | Порты TCP 21115–21117, UDP 21116, 21118–21119 для веб-клиента | ✅ | https://rustdesk.com/docs/en/self-host/rustdesk-server-oss/docker/ | 21116 нужен и по TCP, и по UDP |
| 17 | Обязательный флаг `-k _` | 🟡 | https://github.com/rustdesk/rustdesk-server/blob/master/docs/environment-variables.md | hbbs по умолчанию уже загружает/создаёт ключ; hbbr по умолчанию ключ не проверяет — для него `-k _` нужен |
| 18 | Azure Artifact Signing Public Trust: список регионов, Украины нет | 🟡 | https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart | Список стран совпадает; Украина действительно отсутствует. Слово «только» и точный состав списка сверены с текстом страницы |
| 19 | Эксперимент VirusTotal, обсуждение #13770, декабрь 2025 | ✅ | https://github.com/rustdesk/rustdesk/discussions/13770 | 2025-12-10; таблица: x86 13/72, 1/71, 0/72; x64 1/72, 2/72, 0/71 (без подписи / отозванный EV / действительный OV) |
| 20 | 1.5.3 убрал named-pipe механизм установщика, который блокировал F-Secure | ✅ | https://github.com/rustdesk/rustdesk/releases/tag/1.5.3 | PR #16889 |
| 21 | С 1.5.1 проверка подписанных метаданных обновлений | ✅ | https://github.com/rustdesk/rustdesk/releases/tag/1.5.1 | PR #15914 |
| 22 | Точки брендинга: Cargo.toml, config.rs (APP_NAME, RENDEZVOUS_SERVERS, RS_PUB_KEY), src/lang | ✅ | дерево и файлы тега 1.5.5 | `src/server.rs` упоминаний ключа/серверов не содержит |
| 23 | Правила локализации и Android (ffi.FFI, @Keep) из AGENTS.md | ✅ | https://github.com/rustdesk/rustdesk/blob/1.5.5/AGENTS.md | |
| 24 | Полная ночная сборка в GitHub Actions 1,5–2 часа | ❓ | — | rdgen указывает 30–45 минут для своих сборок |
| 25 | macOS: без Apple Developer, подписи и нотаризации Gatekeeper блокирует | ❓ | — | Общеизвестно, но в этой проверке с документацией Apple не сверялось |
| 26 | HopToDesk / Tenvo: цены, проблемы, issue #2778 | ❓ | — | Не проверялось; на решения не влияет |
| 27 | Требование хранить ключи Code Signing на аппаратном носителе | ❓ | — | Не проверялось |

## Список ссылок

- RustDesk: https://github.com/rustdesk/rustdesk
- Релизы RustDesk: https://github.com/rustdesk/rustdesk/releases
- CI-файл сборки тега 1.5.5: https://github.com/rustdesk/rustdesk/blob/1.5.5/.github/workflows/flutter-build.yml
- AGENTS.md тега 1.5.5: https://github.com/rustdesk/rustdesk/blob/1.5.5/AGENTS.md
- Обсуждение #13770: https://github.com/rustdesk/rustdesk/discussions/13770
- Обсуждение о товарном знаке #4022: https://github.com/rustdesk/rustdesk/discussions/4022
- RustDesk Server: https://github.com/rustdesk/rustdesk-server
- Переменные окружения сервера: https://github.com/rustdesk/rustdesk-server/blob/master/docs/environment-variables.md
- Документация self-host: https://rustdesk.com/docs/en/self-host/
- Docker: https://rustdesk.com/docs/en/self-host/rustdesk-server-oss/docker/
- DVForge: https://github.com/VenimK/DVForge
- rdgen: https://github.com/bryangerlach/rdgen
- rdgen-cli: https://github.com/AlekseyLapunov/rdgen-cli
- wztx/rustdesk-client: https://github.com/wztx/rustdesk-client
- Gecka-Desk: https://github.com/Gecka-Apps/Gecka-Desk
- lejianwen/rustdesk-api: https://github.com/lejianwen/rustdesk-api
- sctgdesk-api-server: https://github.com/sctg-development/sctgdesk-api-server
- remotedisplay: https://github.com/SamuelRioTz/remotedisplay
- Azure Artifact Signing quickstart: https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart
- Текст AGPL-3.0: https://www.gnu.org/licenses/agpl-3.0.txt
- VirusTotal: https://www.virustotal.com/
