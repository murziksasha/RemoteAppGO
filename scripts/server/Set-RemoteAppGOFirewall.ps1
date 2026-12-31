<#
.SYNOPSIS
Configures or removes VPN-only Windows Firewall rules for the RemoteAppGO server.

.DESCRIPTION
Allows inbound connections to hbbs and hbbr only through the Tailscale network
adapter and only from 100.64.0.0/10. By default opens TCP 21115-21117 and UDP 21116.
Calling the script without -IncludeWebClient removes previously created WebSocket rules.

.PARAMETER ConfigPath
Path to the server configuration file. Defaults to server.config.psd1 next to this script.

.PARAMETER EnvFile
Optional .env file with overrides.

.PARAMETER IncludeWebClient
Also open TCP 21118 and 21119 for a web client, restricted to Tailscale.

.PARAMETER Remove
Remove all firewall rules created for the RemoteAppGO server.

.EXAMPLE
.\Set-RemoteAppGOFirewall.ps1 -WhatIf

.EXAMPLE
.\Set-RemoteAppGOFirewall.ps1 -Remove
#>
[CmdletBinding(SupportsShouldProcess = $true, DefaultParameterSetName = 'Apply')]
param(
    [string]$ConfigPath,
    [string]$EnvFile,
    [Parameter(ParameterSetName = 'Apply')][switch]$IncludeWebClient,
    [Parameter(ParameterSetName = 'Remove', Mandatory = $true)][switch]$Remove
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'RemoteAppGOServer.psm1') -Force

try {
    $configArgs = @{}
    if ($ConfigPath) { $configArgs.ConfigPath = $ConfigPath }
    if ($EnvFile) { $configArgs.EnvFile = $EnvFile }
    $config = Get-RAConfig @configArgs
    Assert-RAAdmin

    $applyArgs = @{
        Config = $config
        IncludeWebClient = $IncludeWebClient
        Remove = $Remove
        WhatIf = [bool]$WhatIfPreference
    }
    Set-RAFirewall @applyArgs

    if (-not $Remove) {
        foreach ($problem in @(Test-RAFirewallProfile | Where-Object { $_ })) { Write-Warning $problem }
        foreach ($rule in @(Find-RAExtraFirewallRules -Config $config)) {
            if ($rule) {
                Write-Warning "Additional inbound allow rule for the server programs: '$($rule.DisplayName)' ($($rule.Name))."
            }
        }
    }
}
catch {
    [Console]::Error.WriteLine("ERROR: $($_.Exception.Message)")
    exit 1
}
