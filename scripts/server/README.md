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

Справка по скрипту: `Get-Help .\scripts\server\Install-RemoteAppGOServer.ps1 -Full`.
