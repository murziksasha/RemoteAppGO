<#
.SYNOPSIS
Backs up the RemoteAppGO server keys and database.

.DESCRIPTION
Briefly stops running RemoteAppGO services, copies the server keys and database
to a new timestamped folder, verifies the copies and restarts the services that
were running. The backup contains the private server key and must be stored safely.
Existing backups are never overwritten.

.PARAMETER Destination
Local folder outside the server directories and outside any git repository,
for example a folder on a USB drive.

.PARAMETER ConfigPath
Path to the server configuration file. Defaults to server.config.psd1 next to this script.

.PARAMETER EnvFile
Optional .env file with overrides.

.EXAMPLE
.\Backup-RemoteAppGOKeys.ps1 -Destination E:\RemoteAppGO-Backup

.EXAMPLE
.\Backup-RemoteAppGOKeys.ps1 -Destination E:\RemoteAppGO-Backup -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true)][string]$Destination,
    [string]$ConfigPath,
    [string]$EnvFile
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'RemoteAppGOServer.psm1') -Force

try {
    $configArgs = @{}
    if ($ConfigPath) { $configArgs.ConfigPath = $ConfigPath }
    if ($EnvFile) { $configArgs.EnvFile = $EnvFile }
    $config = Get-RAConfig @configArgs
    Assert-RAAdmin
    if (-not (Assert-RAManagedInstall -Config $config)) { throw "RemoteAppGO server is not installed in $($config.InstallDir)." }
    [void](Get-RABackupFiles -Config $config)
    $targetRoot = Resolve-RABackupDestination -Config $config -Destination $Destination

    if ($Destination -match '(?i)onedrive|dropbox|google.?drive|icloud|yandex') {
        Write-Warning 'The destination looks like a cloud-synced folder. Store cloud copies only in encrypted form.'
    }
    foreach ($name in @($config.HbbsService, $config.HbbrService)) {
        [void](Get-RAOwnedService -Config $config -Name $name)
    }

    $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss', [Globalization.CultureInfo]::InvariantCulture)
    $folder = Join-RAPath $targetRoot "RemoteAppGO-backup-$stamp"
    if (Test-Path -LiteralPath $folder) {
        $folder += '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    }

    if ($PSCmdlet.ShouldProcess($folder, 'Stop server services briefly and back up keys and database')) {
        $running = @()
        foreach ($name in @($config.HbbsService, $config.HbbrService)) {
            $service = Get-RAOwnedService -Config $config -Name $name
            if ($service -and $service.State -ne 'Stopped') { $running += $name }
        }

        $copied = $false
        $copyError = $null
        $restartErrors = @()
        try {
            [void](New-Item -ItemType Directory -Path $folder -Force)
            try {
                Set-RADirectoryAcl -Path $folder
            }
            catch {
                Write-Warning "Could not restrict access to the backup folder. The drive may not support Windows permissions. Store this backup securely. $($_.Exception.Message)"
            }
            [void](Stop-RAServices -Config $config)
            foreach ($name in @(Get-RABackupFiles -Config $config)) {
                $source = Join-RAPath $config.DataDir $name
                $target = Join-RAPath $folder $name
                Assert-RANoReparsePoint -Path $source
                Copy-Item -LiteralPath $source -Destination $target
                Assert-RAFileHash -Path $target -Expected (Get-RAFileHash -Path $source)
            }
            $copied = $true
        }
        catch {
            $copyError = $_
        }
        finally {
            foreach ($name in $running) {
                try {
                    Start-RAService -Name $name
                    $component = 'hbbs'
                    if ($name -eq $config.HbbrService) { $component = 'hbbr' }
                    Wait-RAComponent -Config $config -Component $component
                }
                catch {
                    $restartErrors += "$name : $($_.Exception.Message)"
                }
            }
        }

        if (-not $copied) {
            if (Test-Path -LiteralPath $folder) {
                Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue
            }
            if ($restartErrors.Count -gt 0) { Write-Warning ("Services did not restart: " + ($restartErrors -join '; ')) }
            throw $copyError
        }

        Write-RATextFile -Path (Join-RAPath $config.DataDir '.last-backup') -Content ((Get-Date).ToUniversalTime().ToString('o', [Globalization.CultureInfo]::InvariantCulture))
        Write-Host "Backup created: $folder"
        Write-Host 'The backup contains the private server key. Keep a copy off this laptop.'
        if ($restartErrors.Count -gt 0) {
            throw ("Backup was created, but services did not restart: " + ($restartErrors -join '; '))
        }
    }
}
catch {
    [Console]::Error.WriteLine("ERROR: $($_.Exception.Message)")
    exit 1
}
