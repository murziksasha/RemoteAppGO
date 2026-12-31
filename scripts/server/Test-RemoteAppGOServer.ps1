<#
.SYNOPSIS
Checks the health of the RemoteAppGO home server without changing anything.

.DESCRIPTION
Checks services, listening ports, service configuration, firewall rules,
Tailscale, power settings and key files. Prints only the public server key.
Exits with code 0 if there are no errors, or 1 if any check fails.

.PARAMETER ConfigPath
Path to the server configuration file. Defaults to server.config.psd1 next to this script.

.PARAMETER EnvFile
Optional .env file with overrides.

.PARAMETER RelayHost
Full MagicDNS name of the server. Overrides the configured relay host.

.EXAMPLE
.\Test-RemoteAppGOServer.ps1

.EXAMPLE
.\Test-RemoteAppGOServer.ps1 -RelayHost remoteappgo-srv.my-tailnet.ts.net
#>
[CmdletBinding()]
param(
    [string]$ConfigPath,
    [string]$EnvFile,
    [string]$RelayHost
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'RemoteAppGOServer.psm1') -Force

$script:failures = 0
function Write-Check {
    param(
        [ValidateSet('OK', 'WARN', 'FAIL')][string]$Level,
        [string]$Message
    )
    if ($Level -eq 'FAIL') { $script:failures++ }
    Write-Host "[$Level] $Message"
}

function Invoke-Check {
    param(
        [string]$Name,
        [scriptblock]$Action
    )
    try { & $Action }
    catch { Write-Check FAIL "$Name : $($_.Exception.Message)" }
}

try {
    $configArgs = @{ RequireRelay = $true }
    if ($ConfigPath) { $configArgs.ConfigPath = $ConfigPath }
    if ($EnvFile) { $configArgs.EnvFile = $EnvFile }
    if ($RelayHost) { $configArgs.RelayHost = $RelayHost }
    $config = Get-RAConfig @configArgs
    Assert-RAAdmin

    Invoke-Check 'Installation' {
        if (Assert-RAManagedInstall -Config $config) {
            Write-Check OK "Installation: $($config.InstallDir)"
            $versionFile = Join-RAPath $config.BinDir 'versions.txt'
            if (Test-Path -LiteralPath $versionFile) {
                $installed = ([IO.File]::ReadAllText($versionFile)).Trim()
                $expected = 'rustdesk-server ' + $config.Server.Version + '; winsw ' + $config.Wrapper.Version
                if ($installed -eq $expected) { Write-Check OK "Installed versions: $installed" }
                else { Write-Check WARN "Installed versions ($installed) differ from configured versions ($expected)." }
            }
        }
        else { Write-Check FAIL "Server is not installed in $($config.InstallDir)." }
    }

    $map = [ordered]@{ hbbs = $config.HbbsService; hbbr = $config.HbbrService }
    foreach ($component in $map.Keys) {
        $serviceName = $map[$component]
        Invoke-Check "Service $serviceName" {
            $service = Get-RAOwnedService -Config $config -Name $serviceName
            if (-not $service) {
                Write-Check FAIL "Service $serviceName is not installed."
            }
            else {
                if ($service.State -eq 'Running') { Write-Check OK "Service $serviceName is running." }
                else { Write-Check FAIL "Service $serviceName state: $($service.State)." }
                if ($service.StartMode -ne 'Auto') { Write-Check FAIL "Service $serviceName is not set to start automatically." }

                $xmlPath = Join-RAPath $config.BinDir "$serviceName.xml"
                if (-not (Test-Path -LiteralPath $xmlPath -PathType Leaf)) {
                    Write-Check FAIL "Service configuration is missing: $xmlPath"
                }
                else {
                    [xml]$actual = [IO.File]::ReadAllText($xmlPath)
                    [xml]$expectedXml = New-RAServiceXml -Component $component -Config $config
                    $same = $true
                    foreach ($field in @('executable', 'arguments', 'workingdirectory', 'logpath')) {
                        if ([string]$actual.service.$field -ne [string]$expectedXml.service.$field) { $same = $false }
                    }
                    if ($same) { Write-Check OK "Service $serviceName configuration matches." }
                    else { Write-Check FAIL "Service $serviceName configuration differs from the desired configuration. Run the installer again." }
                }
            }
        }
    }

    Invoke-Check 'Ports' {
        $listeners = @(Get-RAPortListeners -Config $config | Where-Object { $null -ne $_ })
        $expectedPorts = @(
            @{ Protocol = 'TCP'; Port = $config.Ports.NatTest },
            @{ Protocol = 'TCP'; Port = $config.Ports.Id },
            @{ Protocol = 'UDP'; Port = $config.Ports.Id },
            @{ Protocol = 'TCP'; Port = $config.Ports.Relay }
        )
        foreach ($expectedPort in $expectedPorts) {
            $found = @($listeners | Where-Object { $_.Protocol -eq $expectedPort.Protocol -and $_.Port -eq $expectedPort.Port })
            $owner = Get-RAPortOwner -Config $config -Port $expectedPort.Port
            $correct = $false
            foreach ($listener in $found) {
                $path = [string](Get-RAProcessPath -ProcessId $listener.ProcessId)
                if ($path.Equals($owner, [StringComparison]::OrdinalIgnoreCase)) { $correct = $true }
            }
            if ($correct) { Write-Check OK "$($expectedPort.Protocol) $($expectedPort.Port) is listening." }
            elseif ($found.Count -gt 0) { Write-Check FAIL "$($expectedPort.Protocol) $($expectedPort.Port) is used by another process." }
            else { Write-Check FAIL "$($expectedPort.Protocol) $($expectedPort.Port) is not listening." }
        }
    }

    Invoke-Check 'Firewall' {
        $problems = @(Test-RAFirewallProfile | Where-Object { $_ })
        foreach ($problem in $problems) { Write-Check FAIL $problem }
        if ($problems.Count -eq 0) { Write-Check OK 'Windows Firewall profiles are enabled.' }

        foreach ($definition in @(Get-RAFirewallDefinitions -Config $config)) {
            if (Test-RAFirewallRule -Expected $definition) {
                Write-Check OK "Firewall rule $($definition.Name) is restricted to VPN."
            }
            else {
                Write-Check FAIL "Firewall rule $($definition.Name) is missing, disabled or incorrect."
            }
        }
        foreach ($definition in @(Get-RAFirewallDefinitions -Config $config -IncludeWebClient | Where-Object { $_.Name -like '*-ws' })) {
            if (Get-NetFirewallRule -Name $definition.Name -ErrorAction SilentlyContinue) {
                if (Test-RAFirewallRule -Expected $definition) {
                    Write-Check OK "Optional firewall rule $($definition.Name) is restricted to VPN."
                }
                else {
                    Write-Check FAIL "Optional firewall rule $($definition.Name) is incorrect."
                }
            }
        }
        foreach ($rule in @(Find-RAExtraFirewallRules -Config $config)) {
            if ($rule) {
                Write-Check FAIL "Additional inbound allow rule for the server programs: '$($rule.DisplayName)' ($($rule.Name))."
            }
        }
    }

    Invoke-Check 'Tailscale' {
        $tailscale = Get-RATailscalePath
        if (-not $tailscale) { throw 'Tailscale is not installed.' }
        $tsService = Get-Service -Name Tailscale -ErrorAction SilentlyContinue
        if (-not $tsService) { Write-Check FAIL 'Tailscale service was not found.' }
        else {
            $tsInfo = Get-CimInstance -ClassName Win32_Service -Filter "Name='Tailscale'"
            if ($tsInfo.StartMode -ne 'Auto') { Write-Check FAIL 'Tailscale service is not set to start automatically.' }
        }

        $statusText = & $tailscale status --json
        if ($LASTEXITCODE -ne 0) { throw 'Could not read Tailscale status.' }
        $status = ($statusText -join [Environment]::NewLine) | ConvertFrom-Json
        if ($status.BackendState -eq 'Running') { Write-Check OK 'Tailscale is connected.' }
        else { Write-Check FAIL "Tailscale state: $($status.BackendState)." }

        $selfName = ([string]$status.Self.DNSName).TrimEnd('.').ToLowerInvariant()
        if ($selfName -eq $config.RelayHost) { Write-Check OK "Tailscale name: $selfName" }
        else { Write-Check FAIL "Tailscale name '$selfName' does not match configured name '$($config.RelayHost)'." }

        if ($status.Self.KeyExpiry) {
            Write-Check WARN "Tailscale key expires at $($status.Self.KeyExpiry). Disable key expiry for the server in the Tailscale admin console."
        }
        else { Write-Check OK 'Tailscale key expiry is disabled.' }

        $prefsText = & $tailscale debug prefs
        if ($LASTEXITCODE -eq 0) {
            $prefs = ($prefsText -join [Environment]::NewLine) | ConvertFrom-Json
            # Tailscale omits ForceDaemon from JSON when it is false.
            $unattended = $prefs.PSObject.Properties['ForceDaemon']
            if ($unattended -and $unattended.Value) { Write-Check OK 'Tailscale unattended mode is enabled.' }
            else { Write-Check WARN 'Tailscale unattended mode is disabled. Run: tailscale set --unattended=true' }
        }

        if (-not (Get-NetAdapter -Name $config.VpnInterfaceAlias -ErrorAction SilentlyContinue)) {
            Write-Check FAIL "Network adapter '$($config.VpnInterfaceAlias)' was not found."
        }
    }

    Invoke-Check 'Power' {
        $scheme = Get-RAActivePowerScheme
        foreach ($definition in @(Get-RAPowerDefinitions)) {
            $value = Get-RAPowerValue -Scheme $scheme -Definition $definition
            if ($value -eq 0) { Write-Check OK "Power: $($definition.Name) does not interrupt the server on AC." }
            elseif ($definition.Lid) { Write-Check WARN 'Closing the lid may suspend the laptop on AC power.' }
            else { Write-Check FAIL "Power: $($definition.Name) is enabled on AC power. Run Set-RemoteAppGOPower.ps1." }
        }
    }

    Invoke-Check 'Keys and backup' {
        $state = Get-RAKeyState -Config $config
        if ($state -eq 'Complete') {
            $publicKey = ([IO.File]::ReadAllText((Join-RAPath $config.DataDir 'id_ed25519.pub'))).Trim()
            if ($publicKey -match '^[A-Za-z0-9+/]{43}=$') {
                Write-Check OK 'Server keys exist.'
                Write-Host "Public key: $publicKey"
            }
            else { Write-Check FAIL 'Public key file has an unexpected format.' }
        }
        else { Write-Check FAIL "Server keys: $state." }
        $reminder = Test-RABackupAge -Config $config
        if ($reminder) { Write-Check WARN $reminder }
    }
}
catch {
    Write-Check FAIL $_.Exception.Message
}

if ($script:failures -gt 0) {
    Write-Host "Health check failed: $($script:failures) error(s)."
    exit 1
}
Write-Host 'Health check passed.'
exit 0
