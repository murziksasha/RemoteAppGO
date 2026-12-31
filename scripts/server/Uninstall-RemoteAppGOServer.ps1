<#
.SYNOPSIS
Removes the RemoteAppGO server services, firewall rules and program files.

.DESCRIPTION
By default keeps the data directory with keys and database, as well as logs,
so the server can be reinstalled with the same identity. Use -RemoveData to
delete keys, database and logs too. Tailscale and separate backups are not removed.
Restore power settings separately with Set-RemoteAppGOPower.ps1 -Restore
before running this script with -RemoveData.

.PARAMETER ConfigPath
Path to the server configuration file. Defaults to server.config.psd1 next to this script.

.PARAMETER EnvFile
Optional .env file with overrides.

.PARAMETER RemoveData
Delete server keys, database, logs and all remaining RemoteAppGO server files.
Asks for confirmation unless -Force is specified.

.PARAMETER Force
Skip the confirmation for -RemoveData.

.EXAMPLE
.\Uninstall-RemoteAppGOServer.ps1 -WhatIf

.EXAMPLE
.\Uninstall-RemoteAppGOServer.ps1 -RemoveData
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [string]$ConfigPath,
    [string]$EnvFile,
    [switch]$RemoveData,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'RemoteAppGOServer.psm1') -Force

try {
    $configArgs = @{}
    if ($ConfigPath) { $configArgs.ConfigPath = $ConfigPath }
    if ($EnvFile) { $configArgs.EnvFile = $EnvFile }
    $config = Get-RAConfig @configArgs
    Assert-RAAdmin

    if (-not (Assert-RAManagedInstall -Config $config)) {
        Write-Host "RemoteAppGO server is not installed in $($config.InstallDir). Nothing to remove."
        return
    }

    $names = @($config.HbbrService, $config.HbbsService)
    foreach ($name in $names) { [void](Get-RAOwnedService -Config $config -Name $name) }
    foreach ($rule in @(Get-RAManagedFirewallNames)) { [void](Assert-RAFirewallOwnership -Name $rule) }

    foreach ($directory in @($config.InstallDir, $config.DataDir)) {
        foreach ($system in @($env:SystemRoot, $env:ProgramFiles, $env:USERPROFILE)) {
            if ($system -and $directory.Equals($system.TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase)) {
                throw "Refusing to remove files from a system or profile directory: $directory"
            }
        }
    }
    Assert-RATreeNoLinks -Path $config.BinDir
    if ($RemoveData) {
        Assert-RATreeNoLinks -Path $config.DataDir
        Assert-RATreeNoLinks -Path $config.InstallDir
    }

    if ($RemoveData -and -not $WhatIfPreference -and -not $Force) {
        Write-Warning "This permanently deletes the server keys and database in $($config.DataDir)."
        $answer = Read-Host "Type DELETE to confirm"
        if ($answer -cne 'DELETE') {
            Write-Host 'Uninstallation cancelled.'
            return
        }
    }

    foreach ($name in $names) {
        $service = Get-RAOwnedService -Config $config -Name $name
        if ($service -and $PSCmdlet.ShouldProcess($name, 'Stop and remove Windows service')) {
            if ($service.State -ne 'Stopped') {
                Stop-Service -Name $name -Force -ErrorAction Stop
                (Get-Service -Name $name).WaitForStatus('Stopped', [TimeSpan]::FromSeconds(30))
            }
            $wrapper = Join-RAPath $config.BinDir "$name.exe"
            if (Test-Path -LiteralPath $wrapper -PathType Leaf) {
                Invoke-RANative -FilePath $wrapper -Arguments @('uninstall')
            }
            else {
                Invoke-RANative -FilePath (Join-Path $env:SystemRoot 'System32\sc.exe') -Arguments @('delete', $name)
            }
            $deadline = (Get-Date).AddSeconds(15)
            while ((Get-Service -Name $name -ErrorAction SilentlyContinue) -and (Get-Date) -lt $deadline) {
                Start-Sleep -Milliseconds 500
            }
            if (Get-Service -Name $name -ErrorAction SilentlyContinue) {
                throw "Service $name is still registered. Close Services or Task Manager windows and run the uninstaller again."
            }
        }
    }

    Set-RAFirewall -Config $config -Remove -WhatIf:$WhatIfPreference

    foreach ($rule in @(Find-RAExtraFirewallRules -Config $config)) {
        if ($rule -and $PSCmdlet.ShouldProcess([string]$rule.DisplayName, 'Remove additional firewall rule for server program')) {
            Remove-NetFirewallRule -Name $rule.Name -ErrorAction Stop
        }
    }

    if (Test-Path -LiteralPath $config.BinDir) {
        if ($PSCmdlet.ShouldProcess($config.BinDir, 'Remove server programs')) {
            Remove-Item -LiteralPath $config.BinDir -Recurse -Force
        }
    }

    if ($RemoveData) {
        foreach ($directory in @($config.DataDir, $config.InstallDir)) {
            if (Test-Path -LiteralPath $directory) {
                if ($PSCmdlet.ShouldProcess($directory, 'Permanently remove server data')) {
                    Remove-Item -LiteralPath $directory -Recurse -Force
                }
            }
        }
    }
    elseif (-not $WhatIfPreference) {
        Write-Host "Server removed. Keys and database retained in $($config.DataDir)."
        if (Test-Path -LiteralPath (Join-RAPath $config.InstallDir 'power-before.json')) {
            Write-Host 'Saved power settings remain. Restore them with Set-RemoteAppGOPower.ps1 -Restore.'
        }
    }
}
catch {
    [Console]::Error.WriteLine("ERROR: $($_.Exception.Message)")
    $failed = $true
}
if ($failed) { exit 1 }
