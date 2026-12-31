# tests/

Автоматические проверки и чек-листы приёмки.

## Серверные скрипты

- `RemoteAppGOServer.Tests.ps1` — тесты Pester 5 для разбора конфигурации, параметров служб, правил файрвола, проверки SHA256, распаковки, питания и резервного копирования. Системные команды Windows заменены заглушками; тесты не устанавливают сервер.
- `PSScriptAnalyzerSettings.psd1` — настройки статического анализатора.

Эти модули нужны только для тестирования, обычно на SashaDesktopPC. На серверном ноутбуке они не требуются.

### Запуск на Windows

В Windows PowerShell 5.1 встроен старый Pester 3.4, поэтому установите Pester 5 отдельно. Это делается один раз и не требует прав администратора:

```powershell
Install-Module Pester -MinimumVersion 5.0.0 -MaximumVersion 5.99.99 -Scope CurrentUser -SkipPublisherCheck
Install-Module PSScriptAnalyzer -Scope CurrentUser -SkipPublisherCheck
```

Откройте новое окно PowerShell в корне репозитория (на SashaDesktopPC: `F:\SSD PROJECT\RemoteAppGO`). Команды подходят для Windows PowerShell 5.1 и PowerShell 7:

```powershell
Import-Module Pester -MinimumVersion 5.0 -MaximumVersion 5.99.99
Import-Module PSScriptAnalyzer

$result = Invoke-Pester -Path .\tests -Output Detailed -PassThru
$result.FailedCount

Invoke-ScriptAnalyzer -Path .\scripts\server -Recurse -Settings .\tests\PSScriptAnalyzerSettings.psd1
```

Если модули установлены только для PowerShell 7, установите их также из Windows PowerShell 5.1, чтобы проверить совместимость с ней.

Правила `PSAvoidUsingWriteHost` и `PSUseSingularNouns` отключены: скрипты выводят интерактивный ход работы, а некоторые функции работают сразу с несколькими объектами.

Модульные тесты не заменяют проверку на самом ноутбуке: запустите там `Test-RemoteAppGOServer.ps1` и проверку с SashaDesktopPC по [инструкции 11](../docs/11-stage1-home-server-runbook.md).

## Планируемое содержимое
- `check-patches` — все патчи применяются чисто к закреплённому тегу.
- `check-secrets` — в репозитории и артефактах нет секретов.
- `check-branding` — метаданные, имена и ресурсы соответствуют бренду.
- `release-checklist.md` — заполненный чек-лист приёмки для каждого релиза.
- `results/` — результаты проверок (без секретов).

Подробно: [../docs/09-testing-and-release-checklist.md](../docs/09-testing-and-release-checklist.md).
