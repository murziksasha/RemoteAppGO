<#
.SYNOPSIS
Starts, stops, restarts or shows the status of the RemoteAppGO server services.

.DESCRIPTION
Controls the Windows services RemoteAppGOHbbr and RemoteAppGOHbbs.
Start and restart start hbbr first, then hbbs. Stop and restart stop hbbs
first, then hbbr. Start, stop and restart require administrator rights: when
run without elevation they start an elevated copy of themselves (UAC prompt)
and return its exit code. Status does not require elevation and prints the
service states, the listening server ports and the Tailscale state.

.PARAMETER Action
Start, Stop, Restart or Status.

.PARAMETER ConfigPath
Path to the server configuration file. Defaults to server.config.psd1 next to this script.

.PARAMETER EnvFile
Optional .env file with overrides.

.EXAMPLE
.\Invoke-RemoteAppGOService.ps1 -Action Status

.EXAMPLE
.\Invoke-RemoteAppGOService.ps1 -Action Restart -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Start', 'Stop', 'Restart', 'Status')]
    [string]$Action,
    [string]$ConfigPath,
    [string]$EnvFile,

    # Internal: used by the elevated copy to return its output to the caller.
    [string]$LogPath
)

$ErrorActionPreference = 'Stop'

function Test-ServiceElevated {
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) { return $false }
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function ConvertTo-ServiceArgument {
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Value)
    if ($Value -notmatch '[\s"]' -and $Value.Length -gt 0) { return $Value }
    # Quote for the Windows command line: double backslashes before a quote.
    $escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return '"' + $escaped + '"'
}

function Invoke-ServiceElevated {
    $hostPath = Join-Path $PSHOME 'powershell.exe'
    if (-not (Test-Path -LiteralPath $hostPath -PathType Leaf)) { $hostPath = (Get-Process -Id $PID).Path }
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (ConvertTo-ServiceArgument $PSCommandPath), '-Action', $Action)
    if ($ConfigPath) { $arguments += @('-ConfigPath', (ConvertTo-ServiceArgument $ConfigPath)) }
    if ($EnvFile) { $arguments += @('-EnvFile', (ConvertTo-ServiceArgument $EnvFile)) }
    if ($WhatIfPreference) { $arguments += '-WhatIf' }
    # The elevated window closes when it finishes, so its output is written to a log and printed here.
    $transcriptPath = Join-Path ([IO.Path]::GetTempPath()) ('RemoteAppGO-service-' + [guid]::NewGuid().ToString('N') + '.log')
    $arguments += @('-LogPath', (ConvertTo-ServiceArgument $transcriptPath))
    Write-Host "Administrator rights are required to perform '$Action'. Requesting elevation..."
    try {
        $process = Start-Process -FilePath $hostPath -ArgumentList $arguments -Verb RunAs -Wait -PassThru -ErrorAction Stop
    }
    catch {
        Remove-Item -LiteralPath $transcriptPath -Force -ErrorAction SilentlyContinue
        [Console]::Error.WriteLine("ERROR: Elevation was cancelled or failed: $($_.Exception.Message)")
        return 1
    }
    if (Test-Path -LiteralPath $transcriptPath -PathType Leaf) {
        foreach ($line in @(Get-Content -LiteralPath $transcriptPath)) { Write-Host $line }
        Remove-Item -LiteralPath $transcriptPath -Force -ErrorAction SilentlyContinue
    }
    if ($null -eq $process.ExitCode) { return 1 }
    return [int]$process.ExitCode
}

function Get-ServiceStateText {
    param([Parameter(Mandatory = $true)][string]$Name)
    $service = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if (-not $service) { return $null }
    $startType = ''
    try { $startType = [string]$service.StartType } catch { $startType = '' }
    if ($startType) { return "$($service.Status) (startup: $startType)" }
    return [string]$service.Status
}

function Start-ServiceChecked {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([Parameter(Mandatory = $true)][string]$Name)
    $service = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if (-not $service) { throw "Service $Name is not installed." }
    if ($service.Status -eq 'Running') {
        Write-Host "Service $Name is already running."
        return
    }
    if ($PSCmdlet.ShouldProcess($Name, 'Start service')) {
        Start-Service -Name $Name -ErrorAction Stop
        (Get-Service -Name $Name).WaitForStatus('Running', [TimeSpan]::FromSeconds(60))
        Write-Host "Service $Name started."
    }
}

function Stop-ServiceChecked {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([Parameter(Mandatory = $true)][string]$Name)
    $service = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if (-not $service) { throw "Service $Name is not installed." }
    if ($service.Status -eq 'Stopped') {
        Write-Host "Service $Name is already stopped."
        return
    }
    if ($PSCmdlet.ShouldProcess($Name, 'Stop service')) {
        Stop-Service -Name $Name -Force -ErrorAction Stop
        (Get-Service -Name $Name).WaitForStatus('Stopped', [TimeSpan]::FromSeconds(60))
        Write-Host "Service $Name stopped."
    }
}

function Show-ServiceStatus {
    param([Parameter(Mandatory = $true)]$Config)
    $healthy = $true
    Write-Host 'Services:'
    foreach ($name in @($Config.HbbrService, $Config.HbbsService)) {
        $state = Get-ServiceStateText -Name $name
        if ($null -eq $state) {
            Write-Host "  $name : not installed"
            $healthy = $false
        }
        else {
            Write-Host "  $name : $state"
            if ($state -notlike 'Running*') { $healthy = $false }
        }
    }

    Write-Host 'Listening ports:'
    $tcp = $null
    $udp = $null
    try { $tcp = @(Get-NetTCPConnection -State Listen -ErrorAction Stop) } catch { $tcp = $null }
    try { $udp = @(Get-NetUDPEndpoint -ErrorAction Stop) } catch { $udp = $null }
    $checks = @(
        @{ Protocol = 'TCP'; Port = [int]$Config.Ports.NatTest; Listeners = $tcp },
        @{ Protocol = 'TCP'; Port = [int]$Config.Ports.Id; Listeners = $tcp },
        @{ Protocol = 'UDP'; Port = [int]$Config.Ports.Id; Listeners = $udp },
        @{ Protocol = 'TCP'; Port = [int]$Config.Ports.Relay; Listeners = $tcp }
    )
    foreach ($check in $checks) {
        $label = "$($check.Protocol) $($check.Port)"
        if ($null -eq $check.Listeners) {
            Write-Host "  $label : unknown (could not query listeners)"
            continue
        }
        $found = @($check.Listeners | Where-Object { $null -ne $_ -and [int]$_.LocalPort -eq $check.Port })
        if ($found.Count -eq 0) {
            Write-Host "  $label : not listening"
            $healthy = $false
        }
        else {
            $addresses = @($found | ForEach-Object { [string]$_.LocalAddress } | Sort-Object -Unique)
            Write-Host "  $label : listening on $($addresses -join ', ')"
        }
    }

    Write-Host 'Tailscale:'
    $tailscale = Get-RATailscalePath
    if (-not $tailscale) {
        Write-Host '  tailscale.exe was not found.'
    }
    else {
        try {
            $json = (& $tailscale status --json 2>$null) -join [Environment]::NewLine
            if ($LASTEXITCODE -ne 0 -or -not $json) { throw "tailscale status exited with code $LASTEXITCODE" }
            $status = $json | ConvertFrom-Json
            $backend = [string]$status.BackendState
            Write-Host "  Backend state: $backend"
            if ($status.Self) {
                $dns = ([string]$status.Self.DNSName).TrimEnd('.')
                if ($dns) { Write-Host "  DNS name: $dns" }
                $ips = @($status.Self.TailscaleIPs | Where-Object { $_ })
                if ($ips.Count -gt 0) { Write-Host "  Tailscale IP: $($ips -join ', ')" }
            }
        }
        catch {
            Write-Host "  Could not read Tailscale status: $($_.Exception.Message)"
        }
    }
    return $healthy
}

$exitCode = 0
$transcriptStarted = $false
if ($LogPath) {
    try {
        Start-Transcript -LiteralPath $LogPath -Force | Out-Null
        $transcriptStarted = $true
    }
    catch { $transcriptStarted = $false }
}
try {
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        throw 'This script controls Windows services and must be run on Windows.'
    }
    if ($Action -ne 'Status' -and -not (Test-ServiceElevated)) {
        exit (Invoke-ServiceElevated)
    }

    Import-Module (Join-Path $PSScriptRoot 'RemoteAppGOServer.psm1') -Force
    $configArgs = @{}
    if ($ConfigPath) { $configArgs.ConfigPath = $ConfigPath }
    if ($EnvFile) { $configArgs.EnvFile = $EnvFile }
    $config = Get-RAConfig @configArgs

    switch ($Action) {
        'Start' {
            Start-ServiceChecked -Name $config.HbbrService
            Start-ServiceChecked -Name $config.HbbsService
        }
        'Stop' {
            Stop-ServiceChecked -Name $config.HbbsService
            Stop-ServiceChecked -Name $config.HbbrService
        }
        'Restart' {
            Stop-ServiceChecked -Name $config.HbbsService
            Stop-ServiceChecked -Name $config.HbbrService
            Start-ServiceChecked -Name $config.HbbrService
            Start-ServiceChecked -Name $config.HbbsService
        }
        'Status' {
            if (-not (Show-ServiceStatus -Config $config)) { $exitCode = 1 }
        }
    }
}
catch {
    [Console]::Error.WriteLine("ERROR: $($_.Exception.Message)")
    $exitCode = 1
}
if ($transcriptStarted) { Stop-Transcript | Out-Null }
exit $exitCode
