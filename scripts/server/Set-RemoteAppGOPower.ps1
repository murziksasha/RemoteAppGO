<#
.SYNOPSIS
Keeps the RemoteAppGO server laptop awake while it is connected to AC power.

.DESCRIPTION
Disables sleep and hibernation on AC power in the active Windows power plan.
Saves the original values to power-before.json in the server installation directory.
Battery settings and display timeout are not changed.

.PARAMETER ConfigPath
Path to the server configuration file. Defaults to server.config.psd1 next to this script.

.PARAMETER EnvFile
Optional .env file with overrides.

.PARAMETER DisableLidSleep
Also do nothing when the laptop lid is closed on AC power.

.PARAMETER Restore
Restore the power settings saved before the first change.

.EXAMPLE
.\Set-RemoteAppGOPower.ps1 -DisableLidSleep -WhatIf

.EXAMPLE
.\Set-RemoteAppGOPower.ps1 -Restore
#>
[CmdletBinding(SupportsShouldProcess = $true, DefaultParameterSetName = 'Apply')]
param(
    [string]$ConfigPath,
    [string]$EnvFile,
    [Parameter(ParameterSetName = 'Apply')][switch]$DisableLidSleep,
    [Parameter(ParameterSetName = 'Restore', Mandatory = $true)][switch]$Restore
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'RemoteAppGOServer.psm1') -Force

try {
    $configArgs = @{}
    if ($ConfigPath) { $configArgs.ConfigPath = $ConfigPath }
    if ($EnvFile) { $configArgs.EnvFile = $EnvFile }
    $config = Get-RAConfig @configArgs
    Assert-RAAdmin
    $managed = Assert-RAManagedInstall -Config $config -AllowNew:( -not $Restore )
    $stateFile = Join-RAPath $config.InstallDir 'power-before.json'
    $definitions = @(Get-RAPowerDefinitions)
    $saved = @()
    if ($managed -and (Test-Path -LiteralPath $stateFile -PathType Leaf)) {
        Assert-RANoReparsePoint -Path $stateFile
        $parsed = [IO.File]::ReadAllText($stateFile) | ConvertFrom-Json
        $saved = @($parsed.Settings)
    }
    $active = Get-RAActivePowerScheme
    $changedSchemes = @()

    if ($Restore) {
        if ($saved.Count -eq 0) {
            Write-Host 'No saved power settings. Nothing to restore.'
            return
        }
        foreach ($entry in $saved) {
            $definition = $definitions | Where-Object { $_.Name -eq $entry.Name } | Select-Object -First 1
            if (-not $definition) { throw "Unknown saved power setting: $($entry.Name)" }
            if ([string]$entry.Scheme -notmatch '^[0-9a-fA-F-]{36}$') { throw 'Invalid power scheme in saved settings.' }
        }
        foreach ($entry in $saved) {
            $definition = $definitions | Where-Object { $_.Name -eq $entry.Name } | Select-Object -First 1
            Set-RAPowerValue -Scheme ([string]$entry.Scheme) -Definition $definition -Value ([int]$entry.Value) -WhatIf:$WhatIfPreference
            $changedSchemes += [string]$entry.Scheme
        }
        if ($PSCmdlet.ShouldProcess($active, 'Apply restored power settings')) {
            if ($changedSchemes -contains $active) {
                Invoke-RANative -FilePath (Join-Path $env:SystemRoot 'System32\powercfg.exe') -Arguments @('/setactive', $active)
            }
            Remove-Item -LiteralPath $stateFile -Force
            Write-Host 'Previous power settings restored.'
        }
        return
    }

    $selected = @($definitions | Where-Object { -not $_.Lid -or $DisableLidSleep })
    $changes = @()
    foreach ($definition in $selected) {
        $current = Get-RAPowerValue -Scheme $active -Definition $definition
        if ($current -ne 0) {
            $changes += [pscustomobject]@{ Definition = $definition; Current = $current }
        }
        else {
            Write-Host "$($definition.Name): already configured."
        }
    }
    if ($changes.Count -eq 0) { return }

    if ($PSCmdlet.ShouldProcess($stateFile, 'Save original power settings')) {
        if (-not $managed) { Initialize-RADirectories -Config $config }
        foreach ($change in $changes) {
            $exists = @($saved | Where-Object { $_.Scheme -eq $active -and $_.Name -eq $change.Definition.Name })
            if ($exists.Count -eq 0) {
                $saved += [pscustomobject]@{ Scheme = $active; Name = $change.Definition.Name; Value = [int]$change.Current }
            }
        }
        $json = ConvertTo-Json -InputObject ([ordered]@{ Settings = @($saved) }) -Depth 4
        Write-RATextFile -Path $stateFile -Content $json
    }
    foreach ($change in $changes) {
        Set-RAPowerValue -Scheme $active -Definition $change.Definition -Value 0 -WhatIf:$WhatIfPreference
    }
    if ($PSCmdlet.ShouldProcess($active, 'Apply power settings')) {
        Invoke-RANative -FilePath (Join-Path $env:SystemRoot 'System32\powercfg.exe') -Arguments @('/setactive', $active)
        Write-Host 'Power settings applied.'
    }
}
catch {
    [Console]::Error.WriteLine("ERROR: $($_.Exception.Message)")
    $failed = $true
}
if ($failed) { exit 1 }
