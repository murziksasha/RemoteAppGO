<#
.SYNOPSIS
Installs or updates the RemoteAppGO home server services on Windows.

.DESCRIPTION
Downloads pinned rustdesk-server and WinSW releases, verifies their SHA256
hashes, configures VPN-only firewall rules and registers automatic Windows
services for hbbs and hbbr. Existing keys and data are preserved.
Run in an elevated Windows PowerShell 5.1 or PowerShell 7 session on the server laptop.

.PARAMETER ConfigPath
Path to the server configuration file. Defaults to server.config.psd1 next to this script.

.PARAMETER EnvFile
Optional .env file. By default the script looks for .env next to the scripts and then in the repository root.

.PARAMETER RelayHost
Full MagicDNS name of this server. Overrides the configured relay host.

.PARAMETER SourceDirectory
Optional folder containing both pinned release files. Use it instead of downloading.
Files in this folder are verified with the same SHA256 hashes.

.PARAMETER IncludeWebClient
Also open the WebSocket ports for a web client, restricted to Tailscale.
Previously enabled WebSocket rules are preserved.

.PARAMETER Force
Restart both services even when the installed files and configuration have not changed.

.EXAMPLE
.\Install-RemoteAppGOServer.ps1 -RelayHost remoteappgo-srv.my-tailnet.ts.net -WhatIf

.EXAMPLE
.\Install-RemoteAppGOServer.ps1
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$ConfigPath,
    [string]$EnvFile,
    [string]$RelayHost,
    [string]$SourceDirectory,
    [switch]$IncludeWebClient,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'RemoteAppGOServer.psm1') -Force

$staging = $null
try {
    $configArgs = @{ RequireRelay = $true }
    if ($ConfigPath) { $configArgs.ConfigPath = $ConfigPath }
    if ($EnvFile) { $configArgs.EnvFile = $EnvFile }
    if ($RelayHost) { $configArgs.RelayHost = $RelayHost }
    $config = Get-RAConfig @configArgs

    Assert-RAAdmin
    if (-not [Environment]::Is64BitOperatingSystem) { throw 'A 64-bit Windows system is required.' }
    if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') {
        throw 'This installer supports Windows x64 only.'
    }
    $dotnet = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -ErrorAction SilentlyContinue
    if (-not $dotnet -or [int]$dotnet.Release -lt 394802) {
        throw '.NET Framework 4.6.2 or later is required by WinSW.'
    }

    [void](Assert-RAManagedInstall -Config $config -AllowNew)
    if ((Get-RAKeyState -Config $config) -eq 'Incomplete') {
        throw "Only one of the server key files exists in $($config.DataDir). Restore both key files from a backup."
    }
    if ((Get-RAKeyState -Config $config) -eq 'Missing' -and
        (Test-Path -LiteralPath (Join-RAPath $config.DataDir 'db_v2.sqlite3'))) {
        throw "A server database exists without keys in $($config.DataDir). Restore the keys from a backup."
    }

    $services = @{}
    foreach ($name in @($config.HbbsService, $config.HbbrService)) {
        $services[$name] = Get-RAOwnedService -Config $config -Name $name
    }

    $tailscale = Get-RATailscalePath
    if (-not $tailscale) { throw 'Tailscale is not installed. Install Tailscale and sign in first.' }
    $statusText = & $tailscale status --json
    if ($LASTEXITCODE -ne 0) { throw 'Could not read Tailscale status.' }
    $status = ($statusText -join [Environment]::NewLine) | ConvertFrom-Json
    if ($status.BackendState -ne 'Running') { throw 'Tailscale is not connected. Sign in and connect Tailscale first.' }
    $selfName = ([string]$status.Self.DNSName).TrimEnd('.').ToLowerInvariant()
    if ($selfName -ne $config.RelayHost) {
        throw "Configured server name '$($config.RelayHost)' does not match this laptop's Tailscale name '$selfName'."
    }
    if (-not (Get-NetAdapter -Name $config.VpnInterfaceAlias -ErrorAction SilentlyContinue)) {
        throw "Network adapter '$($config.VpnInterfaceAlias)' not found."
    }
    $firewallProblems = @(Test-RAFirewallProfile | Where-Object { $_ })
    if ($firewallProblems.Count -gt 0) { throw ($firewallProblems -join ' ') }
    Assert-RAPortsAvailable -Config $config

    foreach ($web in @('RemoteAppGO-Server-hbbs-ws', 'RemoteAppGO-Server-hbbr-ws')) {
        if (Assert-RAFirewallOwnership -Name $web) { $IncludeWebClient = [switch]$true }
    }

    $xml = @{
        hbbs = (New-RAServiceXml -Component hbbs -Config $config)
        hbbr = (New-RAServiceXml -Component hbbr -Config $config)
    }

    if ($WhatIfPreference) {
        [void]$PSCmdlet.ShouldProcess($config.InstallDir, "Download and verify rustdesk-server $($config.Server.Version) and WinSW $($config.Wrapper.Version)")
        [void]$PSCmdlet.ShouldProcess($config.InstallDir, "Create protected directories; data: $($config.DataDir)")
        Set-RAFirewall -Config $config -IncludeWebClient:$IncludeWebClient -WhatIf
        foreach ($component in @('hbbs', 'hbbr')) {
            $arguments = (Get-RAServerArguments -Component $component -Config $config) -join ' '
            [void]$PSCmdlet.ShouldProcess($component, "Install and start Windows service with arguments: $arguments")
        }
        return
    }
    if (-not $PSCmdlet.ShouldProcess($config.InstallDir, 'Install RemoteAppGO server')) { return }

    Initialize-RADirectories -Config $config
    $staging = Join-RAPath $config.InstallDir ('.staging-' + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $staging)
    Set-RADirectoryAcl -Path $staging

    Write-Host "Preparing rustdesk-server $($config.Server.Version) and WinSW $($config.Wrapper.Version)..."
    $archive = Save-RADownload -Package $config.Server -Directory $staging -SourceDirectory $SourceDirectory
    $wrapper = Save-RADownload -Package $config.Wrapper -Directory $staging -SourceDirectory $SourceDirectory
    $extracted = Expand-RAServerArchive -Archive $archive -Directory $staging -Prefix $config.Server.ArchivePrefix

    $files = @(
        @{ Source = $extracted.hbbs; Target = (Join-RAPath $config.BinDir 'hbbs.exe') },
        @{ Source = $extracted.hbbr; Target = (Join-RAPath $config.BinDir 'hbbr.exe') }
    )
    $map = @{ hbbs = $config.HbbsService; hbbr = $config.HbbrService }
    foreach ($component in @('hbbs', 'hbbr')) {
        $name = $map[$component]
        $xmlFile = Join-RAPath $staging "$name.xml"
        Write-RATextFile -Path $xmlFile -Content $xml[$component]
        $files += @{ Source = $wrapper; Target = (Join-RAPath $config.BinDir "$name.exe") }
        $files += @{ Source = $xmlFile; Target = (Join-RAPath $config.BinDir "$name.xml") }
    }

    $changed = @()
    foreach ($file in $files) {
        Assert-RANoReparsePoint -Path $file.Target
        if (-not (Test-Path -LiteralPath $file.Target -PathType Leaf) -or
            (Get-RAFileHash -Path $file.Target) -ne (Get-RAFileHash -Path $file.Source)) {
            $changed += $file
        }
    }

    $versionFile = Join-RAPath $config.BinDir 'versions.txt'
    $versionText = 'rustdesk-server ' + $config.Server.Version + '; winsw ' + $config.Wrapper.Version + [char]10
    $upgrading = $false
    if (Test-Path -LiteralPath $versionFile) {
        $upgrading = ([IO.File]::ReadAllText($versionFile) -ne $versionText)
    }
    if ($upgrading) {
        Write-Warning 'The server version is changing. Make sure you have a current backup from Backup-RemoteAppGOKeys.ps1.'
    }

    # Create restrictive firewall rules before starting any server process.
    Set-RAFirewall -Config $config -IncludeWebClient:$IncludeWebClient

    $needsRestart = [bool]$Force -or $changed.Count -gt 0
    $previousRunning = @()
    foreach ($name in @($config.HbbsService, $config.HbbrService)) {
        if ($services[$name] -and $services[$name].State -eq 'Running') { $previousRunning += $name }
    }

    $backupDir = Join-RAPath $staging 'previous'
    [void](New-Item -ItemType Directory -Path $backupDir)
    $replaced = @()

    try {
        if ($needsRestart) {
            [void](Stop-RAServices -Config $config)
            $i = 0
            foreach ($file in $changed) {
                $i++
                $saved = Join-RAPath $backupDir ([string]$i)
                $existed = Test-Path -LiteralPath $file.Target -PathType Leaf
                if ($existed) { Copy-Item -LiteralPath $file.Target -Destination $saved -Force }
                $replaced += @{ Target = $file.Target; Saved = $saved; Existed = $existed }
                Copy-Item -LiteralPath $file.Source -Destination $file.Target -Force
            }
        }

        foreach ($component in @('hbbs', 'hbbr')) {
            $name = $map[$component]
            if (-not (Get-RAOwnedService -Config $config -Name $name)) {
                Invoke-RANative -FilePath (Join-RAPath $config.BinDir "$name.exe") -Arguments @('install')
            }
            $sc = Join-Path $env:SystemRoot 'System32\sc.exe'
            Invoke-RANative -FilePath $sc -Arguments @('config', $name, 'start=', 'delayed-auto')
            Invoke-RANative -FilePath $sc -Arguments @('failure', $name, 'reset=', '86400', 'actions=', 'restart/10000/restart/30000/restart/60000')
            Invoke-RANative -FilePath $sc -Arguments @('failureflag', $name, '1')
        }

        foreach ($component in @('hbbs', 'hbbr')) {
            Start-RAService -Name $map[$component]
            Wait-RAComponent -Config $config -Component $component
        }
        Write-RATextFile -Path $versionFile -Content $versionText
    }
    catch {
        $failure = $_
        if ($replaced.Count -gt 0) {
            Write-Warning 'Installation failed. Restoring previous program files.'
            try {
                [void](Stop-RAServices -Config $config)
                for ($j = $replaced.Count - 1; $j -ge 0; $j--) {
                    $entry = $replaced[$j]
                    if ($entry.Existed) {
                        Copy-Item -LiteralPath $entry.Saved -Destination $entry.Target -Force
                    }
                    elseif (Test-Path -LiteralPath $entry.Target) {
                        $baseName = [IO.Path]::GetFileNameWithoutExtension($entry.Target)
                        # Keep wrapper files if a new service was already registered, so it can still be removed.
                        $registered = $false
                        foreach ($name in @($config.HbbsService, $config.HbbrService)) {
                            if ($baseName -eq $name -and (Get-RAOwnedService -Config $config -Name $name)) { $registered = $true }
                        }
                        if (-not $registered) { Remove-Item -LiteralPath $entry.Target -Force }
                    }
                }
                foreach ($name in @($config.HbbsService, $config.HbbrService)) {
                    if ($previousRunning -contains $name) { Start-RAService -Name $name }
                }
            }
            catch {
                Write-Warning "Could not fully restore the previous installation: $($_.Exception.Message)"
            }
        }
        throw $failure
    }

    foreach ($extraRule in @(Find-RAExtraFirewallRules -Config $config)) {
        if ($extraRule) {
            Write-Warning "Additional inbound allow rule for the server programs: '$($extraRule.DisplayName)' ($($extraRule.Name)). Remove or disable it if it allows wider access."
        }
    }
    $reminder = Test-RABackupAge -Config $config
    if ($reminder) { Write-Warning $reminder }

    $publicKey = ([IO.File]::ReadAllText((Join-RAPath $config.DataDir 'id_ed25519.pub'))).Trim()
    Write-Host 'RemoteAppGO server is running.'
    Write-Host "Server: $($config.RelayHost)"
    Write-Host "Public key: $publicKey"
}
catch {
    [Console]::Error.WriteLine("ERROR: $($_.Exception.Message)")
    $failed = $true
}
finally {
    if ($staging -and (Test-Path -LiteralPath $staging)) {
        Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
    }
}
if ($failed) { exit 1 }
