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

## Домашний сервер и mesh VPN

Дата проверки всех пунктов этого раздела: **2026-12-31**, если не указано иное.

| # | Утверждение | Статус | Источник | Комментарий |
|---|-------------|--------|----------|-------------|
| 28 | KeenDNS Cloud — только HTTP/HTTPS на портах 80, 81, 280, 591, 777, 5080, 8080, 8090, 65080 / 443, 5083, 5443, 8083, 8443, 65083; прямой режим требует публичный IP | ✅ | https://help.keenetic.com/hc/ru/articles/360000400919 ; https://docs.keenetic.com/sprinter/kn-3710/en/15882-dns-service.html | Проверено на стороне владельца и передано в постановке задачи; в этом дополнении страницы повторно не загружались |
| 29 | Tailscale Personal: бесплатно, неограниченные пользовательские устройства, до 6 пользователей, 3 ACL-группы, только некоммерческое использование | ✅ | https://tailscale.com/pricing | |
| 30 | ZeroTier Personal: 10 пользователей, 10 устройств, 1 сеть, 1 администратор; local DNS не входит | ✅ | https://www.zerotier.com/pricing/ | Тарифы действуют с 2026-10-20 |
| 31 | Tailscale на Windows по умолчанию отключается после выхода пользователя или перезагрузки; для работы без входа нужен Run unattended | ✅ | https://tailscale.com/docs/how-to/run-unattended | Служба Tailscale должна быть в автоматическом режиме |
| 32 | Ключи устройств Tailscale по умолчанию истекают через 180 дней; истечение можно отключить | ✅ | https://tailscale.com/docs/how-to/run-unattended | Отключение снижает безопасность |
| 33 | MagicDNS доступен на всех тарифах; полное имя зависит от имени устройства и имени tailnet | ✅ | https://tailscale.com/docs/features/magicdns ; https://tailscale.com/docs/concepts/tailnet-name | Переименование меняет имя |
| 34 | Tailscale IP стабилен, пока устройство зарегистрировано; диапазоны 100.64.0.0/10 и fd7a:115c:a1e0::/48 | ✅ | https://tailscale.com/docs/concepts/ip-and-dns-addresses ; https://tailscale.com/docs/concepts/tailscale-ip-addresses | Администратор может изменить адрес |
| 35 | Tailscale предпочитает прямое соединение, затем peer relay, затем DERP; DERP шифрует трафик, но даёт большую задержку | ✅ | https://tailscale.com/docs/reference/connection-types ; https://tailscale.com/docs/reference/derp-servers | Проверка: tailscale status, tailscale ping |
| 36 | ZeroTier работает как системная служба Windows ZeroTierOneService | ✅ | https://docs.zerotier.com/config/ ; https://docs.zerotier.com/faq/noservice/ | Фактический запуск до входа пользователя на Windows владельца не проверялся |
| 37 | ZeroTier: собственные DNS-имена через beta-сервис ZeroNSD; устройства нужно авторизовать | ✅ | https://docs.zerotier.com/dns/ ; https://docs.zerotier.com/networks/ | |
| 38 | ZeroTier при отсутствии прямого пути передаёт трафик через корневые серверы | ✅ | https://docs.zerotier.com/faq/relaying/ | Проверка: zerotier-cli peers |
| 39 | Процедура ручного назначения постоянного IP в ZeroTier; сроки действия ключей ZeroTier | ❓ | https://docs.zerotier.com/networks/ | Не сверялись |
| 40 | Инцидент безопасности данных ZeroTier 2026-12-21; рекомендуется перенести устройства в сеть, созданную после 2026-12-24 | ✅ | https://docs.zerotier.com/incident-support-faq/ | FAQ опубликован ZeroTier 2026-12-29; перепроверить перед возможным переходом |
| 41 | RustDesk может использовать MagicDNS-имя как ID-сервер | ✅ | https://github.com/tailscale-dev/ScaleTail/blob/main/services/rustdesk-server/README.md ; https://github.com/mattmesmer/rustdesk-tailscale-wsl2-guide | Примеры Tailscale и стороннего автора; с нашей сборкой ещё не проверено |
| 42 | RustDesk работает с 100.x IP в роли ID-сервера | 🟡 | https://github.com/rustdesk/rustdesk-server/blob/master/docs/environment-variables.md | Документация допускает host или IP для адресов серверов; отдельного описания 100.x для hbbs не найдено |
| 43 | hbbs -r принимает host или host:port; если пусто, relay определяется по адресу ID-сервера | ✅ | https://github.com/rustdesk/rustdesk-server/blob/master/docs/environment-variables.md ; https://github.com/rustdesk/rustdesk/blob/1.5.5/src/rendezvous_mediator.rs ; https://github.com/rustdesk/rustdesk-server/blob/1.1.16/src/rendezvous_server.rs | При заданной маске LAN сервер может подменить адрес relay своим локальным IP |
| 44 | RustDesk Direct IP access работает через Tailscale; direct-server, порт по умолчанию 21118 | ✅ | https://tailscale.com/docs/solutions/access-remote-desktops-with-rustdesk ; https://github.com/rustdesk/rustdesk/blob/1.5.5/src/rendezvous_mediator.rs | Tailscale описывает подключение по 100.x IP |
| 45 | Прямое подключение RustDesk по MagicDNS-имени | ❓ | — | Проверить при тестировании |
| 46 | Конфликт порта 21118 между hbbs и клиентом с прямым доступом на одном ноутбуке | 🟡 | https://rustdesk.com/docs/en/self-host/rustdesk-server-oss/docker/ ; исходный код клиента 1.5.5 | Оба по умолчанию используют один номер порта; фактическое поведение на Windows не проверено |
| 47 | rustdesk-server 1.1.16 содержит Windows-архив rustdesk-server-windows-x86_64-unsigned.zip | ✅ | https://github.com/rustdesk/rustdesk-server/releases/tag/1.1.16 | Опубликован 2026-07-20 |
| 48 | RustDesk Server на Windows: NSSM запускает службы без входа пользователя; PM2 проще для рабочего ПК | ✅ | https://rustdesk.com/docs/en/self-host/rustdesk-server-oss/windows/ | Официальная документация считает Linux более надёжным |
| 49 | Параметр NSSM AppDirectory и точные команды для двух служб | ❓ | — | Сверить при установке |
| 50 | New-NetFirewallRule ограничивает правило по InterfaceAlias, Program, LocalAddress и RemoteAddress | ✅ | https://learn.microsoft.com/en-us/powershell/module/netsecurity/new-netfirewallrule | Сами правила не выполнялись |
| 51 | powercfg /change задаёт тайм-ауты сна и гибернации | ✅ | https://learn.microsoft.com/en-us/windows-hardware/design/device-experiences/powercfg-command-line-options | |
| 52 | Автозапуск Docker Desktop привязан ко входу пользователя и по умолчанию выключен; Docker Desktop бесплатен для личного использования | ✅ | https://docs.docker.com/desktop/settings-and-maintenance/settings/ ; https://docs.docker.com/desktop/setup/install/windows-install/ | |
| 53 | Windows Firewall надёжно ограничивает опубликованные порты Docker Desktop VPN-интерфейсом | ❓ | — | Не проверялось |
| 54 | Параметр -b (bind) доступен начиная с rustdesk-server 1.1.17 | ✅ | https://github.com/rustdesk/rustdesk-server/blob/master/docs/environment-variables.md | По документации master; последний релиз — 1.1.16 |
| 55 | Качество прямого соединения Tailscale в сети Tenet | ❓ | — | Измерить на реальных устройствах |

## Этап 1: загрузки сервера

Проверено 2026-12-31.

| Что | Источник |
|-----|----------|
| rustdesk-server 1.1.16, Windows x64; SHA256 из поля `digest` | https://api.github.com/repos/rustdesk/rustdesk-server/releases/tags/1.1.16 |
| WinSW v2.15.0; SHA256 из поля `digest` | https://api.github.com/repos/winsw/winsw/releases/tags/v2.15.0 |
| Конфигурация служб WinSW | https://github.com/winsw/winsw/blob/master/doc/xmlConfigFile.md |
| Журналы WinSW | https://github.com/winsw/winsw/blob/master/doc/loggingAndErrorReporting.md |
| Настройка Tailscale `ForceDaemon` для автономного режима | https://github.com/tailscale/tailscale/blob/main/ipn/prefs.go |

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
