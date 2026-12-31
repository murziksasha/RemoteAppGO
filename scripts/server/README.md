# scripts/server/

Самодостаточный набор скриптов для отдельного домашнего ноутбука-сервера с Windows 11. Репозиторий разрабатывается на SashaDesktopPC; на ноутбук достаточно перенести эту папку целиком. Инструменты сборки и подключение к ПК разработки не нужны.

Подробная инструкция: [docs/11-stage1-home-server-runbook.md](../../docs/11-stage1-home-server-runbook.md).

| Файл | Назначение |
|------|------------|
| `server.config.psd1` | Закреплённые версии, SHA256 и настройки |
| `RemoteAppGOServer.psm1` | Общие функции; не запускается отдельно |
| `Install-RemoteAppGOServer.ps1` | Загрузка, проверка и установка служб hbbs и hbbr |
| `Set-RemoteAppGOFirewall.ps1` | Правила файрвола только для Tailscale; `-Remove` удаляет их |
| `Set-RemoteAppGOPower.ps1` | Настройка питания от сети; `-Restore` возвращает прежние значения |
| `Test-RemoteAppGOServer.ps1` | Проверка сервера; выводит только публичный ключ |
| `Backup-RemoteAppGOKeys.ps1` | Резервная копия ключей и базы |
| `Uninstall-RemoteAppGOServer.ps1` | Удаление сервера; данные сохраняются без `-RemoveData` |
| `Invoke-RemoteAppGOService.ps1` | Запуск, остановка, перезапуск и состояние служб (`-Action Start`, `Stop`, `Restart`, `Status`) |

## Команды npm

В корне репозитория есть `package.json` с командами для управления сервером. Выполняйте их **на ноутбуке-сервере** из корня репозитория (нужны Node.js и npm). Если на ноутбук скопирована только папка `scripts/server/`, запускайте сами PowerShell-скрипты, как описано в инструкции.

Дополнительные параметры передаются после `--` и попадают в PowerShell-скрипт без изменений.

| Команда | Что делает | Права администратора |
|---------|------------|----------------------|
| `npm run server:start` | Запускает службы: сначала `RemoteAppGOHbbr`, затем `RemoteAppGOHbbs` | да; без них команда сама запросит повышение прав (UAC) |
| `npm run server:stop` | Останавливает службы: сначала `RemoteAppGOHbbs`, затем `RemoteAppGOHbbr` | да; без них команда сама запросит повышение прав (UAC) |
| `npm run server:restart` | Останавливает и снова запускает службы в том же порядке | да; без них команда сама запросит повышение прав (UAC) |
| `npm run server:status` | Показывает состояние служб, слушающие порты 21115–21117 и состояние Tailscale | нет |
| `npm run server:test` | Полная проверка сервера (`Test-RemoteAppGOServer.ps1`) | да |
| `npm run server:install` | Установка или обновление сервера (`Install-RemoteAppGOServer.ps1`) | да |
| `npm run server:uninstall` | Удаление сервера (`Uninstall-RemoteAppGOServer.ps1`) | да |
| `npm run server:power` | Настройка питания от сети (`Set-RemoteAppGOPower.ps1`) | да |
| `npm run server:power:restore` | Возврат прежних настроек питания (`Set-RemoteAppGOPower.ps1 -Restore`) | да |
| `npm run server:firewall` | Правила файрвола только для Tailscale (`Set-RemoteAppGOFirewall.ps1`) | да |
| `npm run server:backup` | Резервная копия ключей и базы (`Backup-RemoteAppGOKeys.ps1`) | да |

Примеры:

```powershell
npm run server:status
npm run server:restart
npm run server:start -- -WhatIf
npm run server:power -- -DisableLidSleep
npm run server:power -- -DisableLidSleep -WhatIf
npm run server:firewall -- -IncludeWebClient
npm run server:backup -- -Destination D:\RemoteAppGO-Backup
npm run server:install -- -RelayHost remoteappgo-srv.example-tailnet.ts.net -WhatIf
npm run server:uninstall -- -WhatIf
```

Команды `server:install`, `server:uninstall`, `server:power`, `server:firewall`, `server:backup` и `server:test` вызывают существующие скрипты напрямую и сами права не повышают: если окно не запущено от имени администратора, скрипт завершится с сообщением `Run this script in PowerShell as an administrator.`

Справка по скрипту: `Get-Help .\scripts\server\Install-RemoteAppGOServer.ps1 -Full`.
