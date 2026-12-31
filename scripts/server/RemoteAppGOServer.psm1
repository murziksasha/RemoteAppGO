# Shared functions for the RemoteAppGO home server scripts.
# Compatible with Windows PowerShell 5.1 and PowerShell 7.

function ConvertFrom-RAEnvContent {
    [CmdletBinding()]
    param([AllowEmptyCollection()][AllowEmptyString()][string[]]$Lines = @())

    $result = @{}
    $number = 0
    foreach ($raw in $Lines) {
        $number++
        if ($null -eq $raw) { continue }
        $line = $raw.Trim().TrimStart([char]0xFEFF)
        if ($line.Length -eq 0 -or $line.StartsWith('#')) { continue }
        if ($line -match '^export\s+') { $line = $line -replace '^export\s+', '' }
        $index = $line.IndexOf('=')
        if ($index -lt 1) { throw "Invalid .env line $($number): expected KEY=VALUE." }
        $key = $line.Substring(0, $index).Trim()
        if ($key -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { throw "Invalid .env key on line $($number)." }
        $value = $line.Substring($index + 1).Trim()
        if ($value.Length -ge 1 -and ($value[0] -eq '"' -or $value[0] -eq "'")) {
            $quote = [string]$value[0]
            $end = $value.IndexOf($quote, 1)
            if ($end -lt 1) { throw "Unterminated quote on .env line $($number)." }
            $tail = $value.Substring($end + 1).Trim()
            if ($tail.Length -gt 0 -and -not $tail.StartsWith('#')) { throw "Unexpected text after quote on .env line $($number)." }
            $value = $value.Substring(1, $end - 1)
        }
        else {
            $value = ($value -replace '\s+#.*$', '').Trim()
        }
        $result[$key] = $value
    }
    return $result
}

function ConvertTo-RASafePath {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path)

    $p = $Path.Trim().Replace('/', '\')
    if ($p -notmatch '^[A-Za-z]:\\') { throw "Path must be an absolute local path such as C:\RemoteAppGO\server: $Path" }
    if ($p.Substring(2) -match '[<>:"|?*\x00-\x1f%]') { throw "Path contains unsupported characters: $Path" }
    $parts = @($p.Substring(3).Split('\') | Where-Object { $_ -ne '' })
    if ($parts.Count -eq 0) { throw "A drive root cannot be used: $Path" }
    foreach ($part in $parts) {
        if ($part -eq '.' -or $part -eq '..' -or $part -ne $part.TrimEnd(' ', '.')) {
            throw "Path contains an unsafe segment: $Path"
        }
    }
    return $p.Substring(0, 1).ToUpperInvariant() + ':\' + ($parts -join '\')
}

function Test-RAPathInside {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Parent
    )
    $a = $Path.TrimEnd('\', '/')
    $b = $Parent.TrimEnd('\', '/')
    if ($a.Equals($b, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    return ($a.StartsWith($b + '\', [System.StringComparison]::OrdinalIgnoreCase) -or
            $a.StartsWith($b + '/', [System.StringComparison]::OrdinalIgnoreCase))
}

function Join-RAPath {
    param(
        [Parameter(Mandatory = $true)][string]$Base,
        [Parameter(Mandatory = $true)][string]$Child
    )
    return $Base.TrimEnd('\') + '\' + $Child
}

function ConvertTo-RADnsName {
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Name,
        [int]$ExpectedPort = 21117,
        [switch]$AllowPort
    )
    $n = $Name.Trim().TrimEnd('.').ToLowerInvariant()
    if ($AllowPort -and $n -match '^([^:]+):([0-9]{1,5})$') {
        $n = $Matches[1]
        if ([int]$Matches[2] -ne $ExpectedPort) { throw "Relay port must be $ExpectedPort." }
    }
    if ($n.Length -eq 0) { throw 'Server name is empty.' }
    if ($n -match '[<>]' -or $n -match 'example-tailnet') { throw "Replace the server name placeholder with the full MagicDNS name: $Name" }
    if ($n -match '^[0-9.]+$' -or $n.Contains(':')) { throw "Use a stable DNS name, not an IP address: $Name" }
    if ($n.Length -gt 253 -or -not $n.Contains('.')) { throw "Use the full MagicDNS name of the server: $Name" }
    foreach ($label in $n.Split('.')) {
        if ($label -notmatch '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$') { throw "Invalid DNS name: $Name" }
    }
    return $n
}

function Get-RAEnvFilePath {
    param([string]$EnvFile)
    if ($EnvFile) {
        if (-not (Test-Path -LiteralPath $EnvFile -PathType Leaf)) { throw "Environment file not found: $EnvFile" }
        return (Resolve-Path -LiteralPath $EnvFile).ProviderPath
    }
    $local = Join-Path $PSScriptRoot '.env'
    if (Test-Path -LiteralPath $local -PathType Leaf) { return $local }
    $root = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) '.env'
    if (Test-Path -LiteralPath $root -PathType Leaf) { return $root }
    return $null
}

function Resolve-RAConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][hashtable]$Config,
        [hashtable]$Environment = @{},
        [string]$RelayHost,
        [switch]$RequireRelay
    )

    foreach ($section in @('Server', 'Wrapper')) {
        $item = $Config[$section]
        if ($item -isnot [hashtable]) { throw "Missing configuration section: $section" }
        foreach ($field in @('Version', 'AssetName', 'Url', 'Sha256')) {
            if (-not $item[$field]) { throw "Missing $($section).$($field) in configuration." }
        }
        if ($item.Sha256 -notmatch '^[A-Fa-f0-9]{64}$') { throw "Invalid SHA256 for $section." }
        if ($item.AssetName -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') { throw "Invalid asset name for $section." }
    }
    $serverPrefix = "https://github.com/rustdesk/rustdesk-server/releases/download/$($Config.Server.Version)/"
    $wrapperPrefix = "https://github.com/winsw/winsw/releases/download/v$($Config.Wrapper.Version)/"
    if ($Config.Server.Url -cne ($serverPrefix + $Config.Server.AssetName)) { throw 'Server URL must point to the pinned official rustdesk/rustdesk-server release.' }
    if ($Config.Wrapper.Url -cne ($wrapperPrefix + $Config.Wrapper.AssetName)) { throw 'Wrapper URL must point to the pinned official winsw/winsw release.' }

    if ($Environment.ContainsKey('MESH_VPN') -and $Environment.MESH_VPN -and $Environment.MESH_VPN -ne 'tailscale') {
        throw 'These server scripts currently support only MESH_VPN=tailscale.'
    }

    $ports = $Config.Ports
    foreach ($name in @('NatTest', 'Id', 'Relay', 'IdWebSocket', 'RelayWebSocket')) {
        $value = 0
        if (-not [int]::TryParse([string]$ports[$name], [ref]$value) -or $value -lt 1024 -or $value -gt 65533) {
            throw "Invalid port: $name"
        }
    }
    # hbbs and hbbr derive the remaining ports from their primary ports.
    if ([int]$ports.NatTest -ne ([int]$ports.Id - 1) -or
        [int]$ports.Relay -ne ([int]$ports.Id + 1) -or
        [int]$ports.IdWebSocket -ne ([int]$ports.Id + 2) -or
        [int]$ports.RelayWebSocket -ne ([int]$ports.Id + 3)) {
        throw 'Ports must be consecutive: NatTest = Id - 1, Relay = Id + 1, IdWebSocket = Id + 2, RelayWebSocket = Id + 3.'
    }

    foreach ($name in @($Config.HbbsService, $Config.HbbrService)) {
        if ($name -notmatch '^[A-Za-z][A-Za-z0-9]+$') { throw "Invalid service name: $name" }
    }
    if ($Config.HbbsService -eq $Config.HbbrService) { throw 'Service names must be different.' }
    if ([int]$Config.LogSizeKB -lt 1 -or [int]$Config.LogKeepFiles -lt 1) { throw 'Invalid log rotation settings.' }

    $install = [string]$Config.InstallDir
    if ($Environment.SERVER_INSTALL_DIR) { $install = [string]$Environment.SERVER_INSTALL_DIR }
    $install = ConvertTo-RASafePath $install

    $data = [string]$Config.DataDir
    if ($Environment.SERVER_DATA_DIR) { $data = [string]$Environment.SERVER_DATA_DIR }
    if (-not $data) { $data = Join-RAPath $install 'data' }
    $data = ConvertTo-RASafePath $data

    $bin = Join-RAPath $install 'bin'
    $logs = Join-RAPath $install 'logs'
    if ((Test-RAPathInside $install $data) -or
        (Test-RAPathInside $data $bin) -or (Test-RAPathInside $bin $data) -or
        (Test-RAPathInside $data $logs) -or (Test-RAPathInside $logs $data)) {
        throw 'Data directory must be separate from the installation root, binaries and logs.'
    }

    $vpn = [string]$Config.VpnInterfaceAlias
    if ($Environment.VPN_INTERFACE_ALIAS) { $vpn = [string]$Environment.VPN_INTERFACE_ALIAS }
    if ([string]::IsNullOrWhiteSpace($vpn) -or $vpn -match '[*?]') { throw 'VPN interface alias must name one specific interface.' }
    $ranges = @($Config.VpnRemoteAddresses)
    if ($ranges.Count -eq 0) { throw 'At least one VPN remote address range is required.' }
    foreach ($range in $ranges) {
        if ($range -ne '100.64.0.0/10') { throw "Unsupported VPN address range: $range. Expected 100.64.0.0/10." }
    }

    $resolvedRelay = $null
    $candidate = [string]$Config.RelayHost
    if ($Environment.RENDEZVOUS_SERVER) { $candidate = [string]$Environment.RENDEZVOUS_SERVER }
    $useRelayCandidate = $false
    if ($Environment.RELAY_SERVER) {
        $candidate = [string]$Environment.RELAY_SERVER
        $useRelayCandidate = $true
    }
    if ($RelayHost) {
        $candidate = $RelayHost
        $useRelayCandidate = $true
    }
    if ($RequireRelay) {
        $resolvedRelay = ConvertTo-RADnsName -Name $candidate -ExpectedPort ([int]$ports.Relay) -AllowPort:$useRelayCandidate
    }

    return [pscustomobject]@{
        Server = $Config.Server
        Wrapper = $Config.Wrapper
        InstallDir = $install
        BinDir = $bin
        DataDir = $data
        LogDir = $logs
        Marker = Join-RAPath $install '.remoteappgo-server'
        HbbsService = [string]$Config.HbbsService
        HbbrService = [string]$Config.HbbrService
        Ports = [pscustomobject]@{
            NatTest = [int]$ports.NatTest
            Id = [int]$ports.Id
            Relay = [int]$ports.Relay
            IdWebSocket = [int]$ports.IdWebSocket
            RelayWebSocket = [int]$ports.RelayWebSocket
        }
        RelayHost = $resolvedRelay
        VpnInterfaceAlias = $vpn
        VpnRemoteAddresses = [string[]]$ranges
        LogSizeKB = [int]$Config.LogSizeKB
        LogKeepFiles = [int]$Config.LogKeepFiles
        StartTimeoutSeconds = [int]$Config.StartTimeoutSeconds
        BackupReminderDays = [int]$Config.BackupReminderDays
    }
}

function Get-RAConfig {
    [CmdletBinding()]
    param(
        [string]$ConfigPath,
        [string]$EnvFile,
        [string]$RelayHost,
        [switch]$RequireRelay
    )
    if (-not $ConfigPath) { $ConfigPath = Join-Path $PSScriptRoot 'server.config.psd1' }
    $config = Import-PowerShellDataFile -LiteralPath $ConfigPath
    $environment = @{}
    $path = Get-RAEnvFilePath -EnvFile $EnvFile
    if ($path) {
        $environment = ConvertFrom-RAEnvContent -Lines ([string[]]@(Get-Content -LiteralPath $path -Encoding UTF8))
    }
    return Resolve-RAConfig -Config $config -Environment $environment -RelayHost $RelayHost -RequireRelay:$RequireRelay
}

function Get-RAServerArguments {
    param(
        [Parameter(Mandatory = $true)][ValidateSet('hbbs', 'hbbr')][string]$Component,
        [Parameter(Mandatory = $true)]$Config
    )
    if ($Component -eq 'hbbs') {
        if (-not $Config.RelayHost) { throw 'Relay host is required for hbbs.' }
        $hostName = ConvertTo-RADnsName -Name $Config.RelayHost
        return [string[]]@('-p', [string]$Config.Ports.Id, '-k', '_', '-r', ('{0}:{1}' -f $hostName, $Config.Ports.Relay))
    }
    return [string[]]@('-p', [string]$Config.Ports.Relay, '-k', '_')
}

function New-RAServiceXml {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only generates XML text.')]
    param(
        [Parameter(Mandatory = $true)][ValidateSet('hbbs', 'hbbr')][string]$Component,
        [Parameter(Mandatory = $true)]$Config
    )
    $service = $Config.HbbsService
    if ($Component -eq 'hbbr') { $service = $Config.HbbrService }

    $doc = New-Object System.Xml.XmlDocument
    [void]$doc.AppendChild($doc.CreateXmlDeclaration('1.0', 'utf-8', $null))
    $root = $doc.CreateElement('service')
    [void]$doc.AppendChild($root)

    $values = [ordered]@{
        id = $service
        name = "RemoteAppGO $service"
        description = "RemoteAppGO home server ($Component)"
        executable = (Join-RAPath $Config.BinDir "$Component.exe")
        arguments = ((Get-RAServerArguments -Component $Component -Config $Config) -join ' ')
        workingdirectory = $Config.DataDir
        startmode = 'Automatic'
    }
    foreach ($key in $values.Keys) {
        $element = $doc.CreateElement($key)
        $element.InnerText = [string]$values[$key]
        [void]$root.AppendChild($element)
    }
    [void]$root.AppendChild($doc.CreateElement('delayedAutoStart'))

    $envElement = $doc.CreateElement('env')
    $envElement.SetAttribute('name', 'RUST_LOG')
    $envElement.SetAttribute('value', 'info')
    [void]$root.AppendChild($envElement)

    $logPath = $doc.CreateElement('logpath')
    $logPath.InnerText = $Config.LogDir
    [void]$root.AppendChild($logPath)
    $log = $doc.CreateElement('log')
    $log.SetAttribute('mode', 'roll-by-size')
    $size = $doc.CreateElement('sizeThreshold')
    $size.InnerText = [string]$Config.LogSizeKB
    [void]$log.AppendChild($size)
    $keep = $doc.CreateElement('keepFiles')
    $keep.InnerText = [string]$Config.LogKeepFiles
    [void]$log.AppendChild($keep)
    [void]$root.AppendChild($log)

    foreach ($delay in @('10 sec', '30 sec', '60 sec')) {
        $failure = $doc.CreateElement('onfailure')
        $failure.SetAttribute('action', 'restart')
        $failure.SetAttribute('delay', $delay)
        [void]$root.AppendChild($failure)
    }
    $reset = $doc.CreateElement('resetfailure')
    $reset.InnerText = '1 day'
    [void]$root.AppendChild($reset)

    $settings = New-Object System.Xml.XmlWriterSettings
    $settings.Indent = $true
    $settings.Encoding = New-Object System.Text.UTF8Encoding($false)
    $stream = New-Object System.IO.MemoryStream
    try {
        $writer = [System.Xml.XmlWriter]::Create($stream, $settings)
        try { $doc.Save($writer) } finally { $writer.Dispose() }
        return (New-Object System.Text.UTF8Encoding($false)).GetString($stream.ToArray())
    }
    finally { $stream.Dispose() }
}

function Get-RAFirewallDefinitions {
    param(
        [Parameter(Mandatory = $true)]$Config,
        [switch]$IncludeWebClient
    )
    $items = @(
        @{ Id = 'hbbs-tcp'; Component = 'hbbs'; Protocol = 'TCP'; Ports = @([string]$Config.Ports.NatTest, [string]$Config.Ports.Id) },
        @{ Id = 'hbbs-udp'; Component = 'hbbs'; Protocol = 'UDP'; Ports = @([string]$Config.Ports.Id) },
        @{ Id = 'hbbr-tcp'; Component = 'hbbr'; Protocol = 'TCP'; Ports = @([string]$Config.Ports.Relay) }
    )
    if ($IncludeWebClient) {
        $items += @{ Id = 'hbbs-ws'; Component = 'hbbs'; Protocol = 'TCP'; Ports = @([string]$Config.Ports.IdWebSocket) }
        $items += @{ Id = 'hbbr-ws'; Component = 'hbbr'; Protocol = 'TCP'; Ports = @([string]$Config.Ports.RelayWebSocket) }
    }
    foreach ($item in $items) {
        [pscustomobject]@{
            Name = "RemoteAppGO-Server-$($item.Id)"
            DisplayName = "RemoteAppGO Server $($item.Id) (Tailscale)"
            Group = 'RemoteAppGO Server'
            Direction = 'Inbound'
            Action = 'Allow'
            Enabled = 'True'
            Profile = 'Any'
            Protocol = $item.Protocol
            LocalPort = [string[]]$item.Ports
            Program = (Join-RAPath $Config.BinDir "$($item.Component).exe")
            InterfaceAlias = [string]$Config.VpnInterfaceAlias
            RemoteAddress = [string[]]$Config.VpnRemoteAddresses
        }
    }
}

function Get-RAManagedFirewallNames {
    return @('hbbs-tcp', 'hbbs-udp', 'hbbr-tcp', 'hbbs-ws', 'hbbr-ws') | ForEach-Object { "RemoteAppGO-Server-$_" }
}

function Assert-RAAdmin {
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        throw 'This script changes or checks a Windows server and must be run on Windows.'
    }
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Run this script in PowerShell as an administrator.'
    }
}

function Get-RAFileHash {
    param([Parameter(Mandatory = $true)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Assert-RAFileHash {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Expected
    )
    $actual = Get-RAFileHash -Path $Path
    if ($actual -ne $Expected.ToLowerInvariant()) {
        throw "SHA256 mismatch for $($Path): expected $($Expected.ToLowerInvariant()), got $actual."
    }
}

function Invoke-RANative {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [Parameter(Mandatory = $true)][string[]]$Arguments
    )
    & $FilePath @Arguments | Out-Host
    if ($LASTEXITCODE -ne 0) {
        throw "Command failed with exit code $($LASTEXITCODE): $FilePath $($Arguments -join ' ')"
    }
}

function Assert-RANoReparsePoint {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (Test-Path -LiteralPath $Path) {
        $item = Get-Item -LiteralPath $Path -Force
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw "Refusing to use a link or junction: $Path"
        }
    }
}

function Set-RADirectoryAcl {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [switch]$AllowUsersRead
    )
    if (-not $PSCmdlet.ShouldProcess($Path, 'Restrict directory permissions')) { return }
    $security = New-Object System.Security.AccessControl.DirectorySecurity
    $admin = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')
    $security.SetAccessRuleProtection($true, $false)
    $security.SetOwner($admin)
    $inherit = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    $none = [System.Security.AccessControl.PropagationFlags]::None
    $allow = [System.Security.AccessControl.AccessControlType]::Allow
    foreach ($sidText in @('S-1-5-32-544', 'S-1-5-18')) {
        $sid = New-Object System.Security.Principal.SecurityIdentifier($sidText)
        $rule = New-Object System.Security.AccessControl.FileSystemAccessRule($sid, 'FullControl', $inherit, $none, $allow)
        $security.AddAccessRule($rule)
    }
    if ($AllowUsersRead) {
        $sid = New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-545')
        $rule = New-Object System.Security.AccessControl.FileSystemAccessRule($sid, 'ReadAndExecute', $inherit, $none, $allow)
        $security.AddAccessRule($rule)
    }
    Set-Acl -LiteralPath $Path -AclObject $security
}

function Assert-RAManagedInstall {
    param(
        [Parameter(Mandatory = $true)]$Config,
        [switch]$AllowNew
    )
    foreach ($path in @($Config.InstallDir, $Config.BinDir, $Config.DataDir, $Config.LogDir)) {
        Assert-RANoReparsePoint -Path $path
    }
    if (Test-Path -LiteralPath $Config.Marker -PathType Leaf) {
        Assert-RANoReparsePoint -Path $Config.Marker
        # First line identifies the product; second line records the data directory.
        $lines = @(Get-Content -LiteralPath $Config.Marker -Encoding UTF8)
        if ($lines.Count -lt 2 -or $lines[0] -ne 'RemoteAppGO server') { throw "Invalid installation marker: $($Config.Marker)" }
        if (-not $lines[1].Equals($Config.DataDir, [System.StringComparison]::OrdinalIgnoreCase)) {
            throw "This installation uses a different data directory: $($lines[1]). Restore the previous configuration."
        }
        return $true
    }
    if (-not $AllowNew) { return $false }

    foreach ($path in @($Config.InstallDir, $Config.DataDir)) {
        if (Test-Path -LiteralPath $path) {
            if (-not (Test-Path -LiteralPath $path -PathType Container)) { throw "Not a directory: $path" }
            if (@(Get-ChildItem -LiteralPath $path -Force).Count -gt 0) {
                throw "Directory is not empty and is not managed by RemoteAppGO: $path"
            }
        }
    }
    return $false
}

function Get-RAOwnedService {
    param(
        [Parameter(Mandatory = $true)]$Config,
        [Parameter(Mandatory = $true)][string]$Name
    )
    $service = Get-CimInstance -ClassName Win32_Service -Filter "Name='$Name'" -ErrorAction Stop
    if (-not $service) { return $null }
    $expected = Join-RAPath $Config.BinDir "$Name.exe"
    $actual = ([string]$service.PathName).Trim()
    if ($actual.StartsWith('"')) {
        $end = $actual.IndexOf('"', 1)
        if ($end -gt 0) { $actual = $actual.Substring(1, $end - 1) }
    }
    if (-not $actual.Equals($expected, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Service $Name exists but does not belong to this installation."
    }
    return $service
}

function Stop-RAServices {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([Parameter(Mandatory = $true)]$Config)
    $stopped = @()
    foreach ($name in @($Config.HbbrService, $Config.HbbsService)) {
        $service = Get-RAOwnedService -Config $Config -Name $name
        if ($service -and $service.State -ne 'Stopped') {
            if ($PSCmdlet.ShouldProcess($name, 'Stop service')) {
                Stop-Service -Name $name -Force -ErrorAction Stop
                (Get-Service -Name $name).WaitForStatus('Stopped', [TimeSpan]::FromSeconds(30))
                $stopped += $name
            }
        }
    }
    return $stopped
}

function Start-RAService {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([Parameter(Mandatory = $true)][string]$Name)
    if ($PSCmdlet.ShouldProcess($Name, 'Start service')) {
        $service = Get-Service -Name $Name -ErrorAction Stop
        if ($service.Status -ne 'Running') {
            Start-Service -Name $Name -ErrorAction Stop
            $service.WaitForStatus('Running', [TimeSpan]::FromSeconds(30))
        }
    }
}

function Get-RATailscalePath {
    $command = Get-Command tailscale.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
    foreach ($base in @($env:ProgramFiles, (Get-Item 'Env:ProgramW6432' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Value))) {
        if ($base) {
            $candidate = Join-Path $base 'Tailscale\tailscale.exe'
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
        }
    }
    return $null
}

function Test-RABackupAge {
    param(
        [Parameter(Mandatory = $true)]$Config,
        [datetime]$Now = (Get-Date)
    )
    $stamp = Join-RAPath $Config.DataDir '.last-backup'
    if (-not (Test-Path -LiteralPath $stamp -PathType Leaf)) {
        return 'No backup is recorded. Run Backup-RemoteAppGOKeys.ps1 and store a copy off this laptop.'
    }
    $text = ([string](@(Get-Content -LiteralPath $stamp) -join '')).Trim()
    $date = [datetime]::MinValue
    $ok = [datetime]::TryParseExact($text, 'o', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$date)
    if (-not $ok) { return 'Backup record is unreadable. Run Backup-RemoteAppGOKeys.ps1 again.' }
    $days = ($Now.ToUniversalTime() - $date.ToUniversalTime()).TotalDays
    if ($days -ge $Config.BackupReminderDays) {
        return ('Last backup was {0} days ago. Run Backup-RemoteAppGOKeys.ps1.' -f [int][math]::Floor($days))
    }
    return $null
}

function Find-RAExtraFirewallRules {
    param([Parameter(Mandatory = $true)]$Config)
    $managed = @(Get-RAManagedFirewallNames)
    $programs = @(
        (Join-RAPath $Config.BinDir 'hbbs.exe'),
        (Join-RAPath $Config.BinDir 'hbbr.exe')
    )
    foreach ($rule in @(Get-NetFirewallRule -Direction Inbound -Action Allow -Enabled True -ErrorAction Stop)) {
        if ($managed -contains $rule.Name) { continue }
        $app = $rule | Get-NetFirewallApplicationFilter -ErrorAction SilentlyContinue
        if ($app -and $app.Program -and ($programs -contains [string]$app.Program)) {
            $rule
        }
    }
}


function Write-RATextFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Content
    )
    [IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding($false)))
}

function Initialize-RADirectories {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([Parameter(Mandatory = $true)]$Config)
    $managed = Assert-RAManagedInstall -Config $Config -AllowNew
    if ($PSCmdlet.ShouldProcess($Config.InstallDir, 'Create and protect server directories')) {
        if (-not $managed) {
            if (-not (Test-Path -LiteralPath $Config.InstallDir)) {
                [void](New-Item -ItemType Directory -Path $Config.InstallDir -Force)
            }
            Set-RADirectoryAcl -Path $Config.InstallDir -AllowUsersRead
            $markerText = 'RemoteAppGO server' + [char]10 + $Config.DataDir + [char]10
            Write-RATextFile -Path $Config.Marker -Content $markerText
        }
        else {
            Set-RADirectoryAcl -Path $Config.InstallDir -AllowUsersRead
        }
        foreach ($path in @($Config.BinDir, $Config.DataDir, $Config.LogDir)) {
            if (-not (Test-Path -LiteralPath $path)) {
                [void](New-Item -ItemType Directory -Path $path -Force)
            }
            if ($path -eq $Config.BinDir) {
                Set-RADirectoryAcl -Path $path -AllowUsersRead
            }
            else {
                Set-RADirectoryAcl -Path $path
            }
        }
    }
}

function Test-RAFirewallProfile {
    $problems = @()
    foreach ($firewallProfile in @(Get-NetFirewallProfile -PolicyStore ActiveStore -ErrorAction Stop)) {
        if ([string]$firewallProfile.Enabled -notin @('True', '1')) {
            $problems += "Windows Firewall is disabled for profile $($firewallProfile.Name)."
        }
        if ([string]$firewallProfile.DefaultInboundAction -eq 'Allow') {
            $problems += "Windows Firewall allows inbound connections by default for profile $($firewallProfile.Name)."
        }
    }
    return $problems
}

function Test-RAFirewallRule {
    param([Parameter(Mandatory = $true)]$Expected)
    $rule = Get-NetFirewallRule -Name $Expected.Name -ErrorAction SilentlyContinue
    if (-not $rule) { return $false }
    if ([string]$rule.Enabled -ne 'True' -or [string]$rule.Direction -ne 'Inbound' -or
        [string]$rule.Action -ne 'Allow' -or [string]$rule.Group -ne $Expected.Group) { return $false }
    $port = $rule | Get-NetFirewallPortFilter
    $app = $rule | Get-NetFirewallApplicationFilter
    $address = $rule | Get-NetFirewallAddressFilter
    $iface = $rule | Get-NetFirewallInterfaceFilter

    $protocols = @{ '6' = 'TCP'; '17' = 'UDP' }
    $protocol = [string]$port.Protocol
    if ($protocols.ContainsKey($protocol)) { $protocol = $protocols[$protocol] }
    if ($protocol -ne $Expected.Protocol) { return $false }

    $actualPorts = @($port.LocalPort | ForEach-Object { [string]$_ } | Sort-Object) -join ','
    $wantedPorts = @($Expected.LocalPort | ForEach-Object { [string]$_ } | Sort-Object) -join ','
    if ($actualPorts -ne $wantedPorts) { return $false }
    if (-not ([string]$app.Program).Equals($Expected.Program, [StringComparison]::OrdinalIgnoreCase)) { return $false }

    $actualInterfaces = @($iface.InterfaceAlias)
    if ($actualInterfaces.Count -ne 1 -or [string]$actualInterfaces[0] -ne $Expected.InterfaceAlias) { return $false }

    $remote = @($address.RemoteAddress)
    if ($remote.Count -ne 1) { return $false }
    return ([string]$remote[0] -in @('100.64.0.0/10', '100.64.0.0/255.192.0.0'))
}

function Assert-RAFirewallOwnership {
    param([Parameter(Mandatory = $true)][string]$Name)
    $rule = Get-NetFirewallRule -Name $Name -ErrorAction SilentlyContinue
    if ($rule -and [string]$rule.Group -ne 'RemoteAppGO Server') {
        throw "Firewall rule $Name exists but does not belong to RemoteAppGO."
    }
    return $rule
}

function Set-RAFirewall {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]$Config,
        [switch]$IncludeWebClient,
        [switch]$Remove
    )
    $desired = @()
    if (-not $Remove) {
        $desired = @(Get-RAFirewallDefinitions -Config $Config -IncludeWebClient:$IncludeWebClient)
        if (-not (Get-NetAdapter -Name $Config.VpnInterfaceAlias -ErrorAction SilentlyContinue)) {
            throw "Network adapter '$($Config.VpnInterfaceAlias)' not found. Install Tailscale, sign in and connect first."
        }
    }
    $names = @(Get-RAManagedFirewallNames)
    foreach ($name in $names) { [void](Assert-RAFirewallOwnership -Name $name) }

    foreach ($definition in $desired) {
        if (Test-RAFirewallRule -Expected $definition) {
            Write-Host "Firewall rule is up to date: $($definition.Name)"
            continue
        }
        if ($PSCmdlet.ShouldProcess($definition.Name, 'Set VPN-only firewall rule')) {
            $params = @{
                DisplayName = $definition.DisplayName
                Group = $definition.Group
                Direction = $definition.Direction
                Action = $definition.Action
                Enabled = 'True'
                Profile = $definition.Profile
                Protocol = $definition.Protocol
                LocalPort = $definition.LocalPort
                Program = $definition.Program
                InterfaceAlias = $definition.InterfaceAlias
                RemoteAddress = $definition.RemoteAddress
            }
            if (Get-NetFirewallRule -Name $definition.Name -ErrorAction SilentlyContinue) {
                # Disable first so a partially updated rule never allows unrestricted traffic.
                Disable-NetFirewallRule -Name $definition.Name -ErrorAction Stop
                try {
                    Set-NetFirewallRule -Name $definition.Name @params -ErrorAction Stop
                }
                catch {
                    Disable-NetFirewallRule -Name $definition.Name -ErrorAction SilentlyContinue
                    throw
                }
            }
            else {
                New-NetFirewallRule -Name $definition.Name @params -ErrorAction Stop | Out-Null
            }
            if (-not (Test-RAFirewallRule -Expected $definition)) {
                Disable-NetFirewallRule -Name $definition.Name -ErrorAction SilentlyContinue
                throw "Firewall rule could not be verified and was disabled: $($definition.Name)"
            }
        }
    }
    $wanted = @($desired | ForEach-Object { $_.Name })
    foreach ($name in $names) {
        if ($wanted -notcontains $name) {
            if (Get-NetFirewallRule -Name $name -ErrorAction SilentlyContinue) {
                if ($PSCmdlet.ShouldProcess($name, 'Remove firewall rule')) {
                    Remove-NetFirewallRule -Name $name -ErrorAction Stop
                }
            }
        }
    }
}

function Get-RAPortListeners {
    param([Parameter(Mandatory = $true)]$Config)
    $tcpPorts = @($Config.Ports.NatTest, $Config.Ports.Id, $Config.Ports.Relay, $Config.Ports.IdWebSocket, $Config.Ports.RelayWebSocket)
    foreach ($item in @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue)) {
        if ($null -ne $item -and $tcpPorts -contains [int]$item.LocalPort) {
            [pscustomobject]@{ Protocol = 'TCP'; Port = [int]$item.LocalPort; ProcessId = [int]$item.OwningProcess }
        }
    }
    foreach ($item in @(Get-NetUDPEndpoint -ErrorAction SilentlyContinue)) {
        if ($null -ne $item -and [int]$item.LocalPort -eq [int]$Config.Ports.Id) {
            [pscustomobject]@{ Protocol = 'UDP'; Port = [int]$item.LocalPort; ProcessId = [int]$item.OwningProcess }
        }
    }
}

function Get-RAProcessPath {
    param([int]$ProcessId = 0)
    $process = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue
    if ($process) {
        try { return [string]$process.Path } catch { return '' }
    }
    return ''
}

function Get-RAPortOwner {
    param(
        [Parameter(Mandatory = $true)]$Config,
        [Parameter(Mandatory = $true)][int]$Port
    )
    if ($Port -eq $Config.Ports.Relay -or $Port -eq $Config.Ports.RelayWebSocket) {
        return Join-RAPath $Config.BinDir 'hbbr.exe'
    }
    return Join-RAPath $Config.BinDir 'hbbs.exe'
}

function Assert-RAPortsAvailable {
    param([Parameter(Mandatory = $true)]$Config)
    foreach ($listener in @(Get-RAPortListeners -Config $Config)) {
        if ($null -eq $listener) { continue }
        $expected = Get-RAPortOwner -Config $Config -Port $listener.Port
        $actual = [string](Get-RAProcessPath -ProcessId $listener.ProcessId)
        if (-not $actual.Equals($expected, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Port $($listener.Protocol) $($listener.Port) is used by another process (PID $($listener.ProcessId))."
        }
    }
}

function Get-RAKeyState {
    param([Parameter(Mandatory = $true)]$Config)
    $private = Join-RAPath $Config.DataDir 'id_ed25519'
    $public = Join-RAPath $Config.DataDir 'id_ed25519.pub'
    $hasPrivate = Test-Path -LiteralPath $private -PathType Leaf
    $hasPublic = Test-Path -LiteralPath $public -PathType Leaf
    if ($hasPrivate -and $hasPublic) { return 'Complete' }
    if (-not $hasPrivate -and -not $hasPublic) { return 'Missing' }
    return 'Incomplete'
}

function Save-RADownload {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Package,
        [Parameter(Mandatory = $true)][string]$Directory,
        [string]$SourceDirectory
    )
    $target = Join-Path $Directory $Package.AssetName
    if ($SourceDirectory) {
        $source = Join-Path $SourceDirectory $Package.AssetName
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "Package not found: $source" }
        Copy-Item -LiteralPath $source -Destination $target -Force
    }
    else {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $oldProgress = $ProgressPreference
        try {
            $ProgressPreference = 'SilentlyContinue'
            Invoke-WebRequest -UseBasicParsing -Uri $Package.Url -OutFile $target -ErrorAction Stop
        }
        finally { $ProgressPreference = $oldProgress }
    }
    try {
        Assert-RAFileHash -Path $target -Expected $Package.Sha256
    }
    catch {
        Remove-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue
        throw
    }
    return $target
}

function Expand-RAServerArchive {
    param(
        [Parameter(Mandatory = $true)][string]$Archive,
        [Parameter(Mandatory = $true)][string]$Directory,
        [string]$Prefix = 'x86_64/'
    )
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        $result = @{}
        foreach ($component in @('hbbs', 'hbbr')) {
            $entryName = $Prefix + $component + '.exe'
            $foundEntries = @($zip.Entries | Where-Object { $_.FullName -ceq $entryName })
            if ($foundEntries.Count -ne 1) { throw "Archive must contain exactly one $entryName." }
            $target = Join-Path $Directory "$component.exe"
            $inputStream = $foundEntries[0].Open()
            try {
                $outputStream = [IO.File]::Create($target)
                try { $inputStream.CopyTo($outputStream) } finally { $outputStream.Dispose() }
            }
            finally { $inputStream.Dispose() }
            $result[$component] = $target
        }
        return $result
    }
    finally { $zip.Dispose() }
}

function Wait-RAComponent {
    param(
        [Parameter(Mandatory = $true)]$Config,
        [Parameter(Mandatory = $true)][ValidateSet('hbbs', 'hbbr')][string]$Component
    )
    $deadline = (Get-Date).AddSeconds($Config.StartTimeoutSeconds)
    do {
        $listeners = @(Get-RAPortListeners -Config $Config | Where-Object { $null -ne $_ })
        if ($Component -eq 'hbbs') {
            $serviceName = $Config.HbbsService
            $required = @(
                "TCP:$($Config.Ports.NatTest)",
                "TCP:$($Config.Ports.Id)",
                "UDP:$($Config.Ports.Id)"
            )
        }
        else {
            $serviceName = $Config.HbbrService
            $required = @("TCP:$($Config.Ports.Relay)")
        }
        $ready = $true
        foreach ($need in $required) {
            $found = $false
            foreach ($listener in $listeners) {
                if ("$($listener.Protocol):$($listener.Port)" -eq $need) {
                    $expected = Get-RAPortOwner -Config $Config -Port $listener.Port
                    $actual = [string](Get-RAProcessPath -ProcessId $listener.ProcessId)
                    if ($actual.Equals($expected, [StringComparison]::OrdinalIgnoreCase)) { $found = $true }
                }
            }
            if (-not $found) { $ready = $false }
        }
        $service = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
        if (-not $service -or [string]$service.Status -ne 'Running') { $ready = $false }
        if ((Get-RAKeyState -Config $Config) -ne 'Complete') { $ready = $false }
        if ($ready) { return }
        Start-Sleep -Seconds 1
    } while ((Get-Date) -lt $deadline)
    throw "$Component did not become ready within $($Config.StartTimeoutSeconds) seconds. See logs in $($Config.LogDir)."
}

function Assert-RATreeNoLinks {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return }
    Assert-RANoReparsePoint -Path $Path
    foreach ($item in @(Get-ChildItem -LiteralPath $Path -Force -Recurse -ErrorAction Stop)) {
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
            throw "Refusing to delete a directory containing a link or junction: $($item.FullName)"
        }
    }
}



function Get-RAActivePowerScheme {
    $powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
    $output = & $powercfg /getactivescheme
    if ($LASTEXITCODE -ne 0) { throw 'Could not read the active power scheme.' }
    $text = $output -join ' '
    $match = [regex]::Match($text, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
    if (-not $match.Success) { throw 'Active power scheme GUID was not found.' }
    return $match.Value.ToLowerInvariant()
}

function Get-RAPowerDefinitions {
    return @(
        [pscustomobject]@{ Name = 'Standby'; Subgroup = '238c9fa8-0aad-41ed-83f4-97be242c8f20'; Setting = '29f6c1db-86da-48c5-9fdb-f2b67b1f44da'; Lid = $false },
        [pscustomobject]@{ Name = 'Hibernate'; Subgroup = '238c9fa8-0aad-41ed-83f4-97be242c8f20'; Setting = '9d7815a6-7ee4-497e-8888-515a05f02364'; Lid = $false },
        [pscustomobject]@{ Name = 'LidClose'; Subgroup = '4f971e89-eebd-4455-a8de-9e59040e7347'; Setting = '5ca83367-6e45-459f-a27b-476b1d01c936'; Lid = $true }
    )
}

function ConvertFrom-RAPowerQuery {
    param([Parameter(Mandatory = $true)][AllowEmptyCollection()][AllowEmptyString()][string[]]$Lines)
    $values = @()
    foreach ($line in $Lines) {
        $m = [regex]::Match($line, ':\s*0x([0-9a-fA-F]+)\s*$')
        if ($m.Success) { $values += [Convert]::ToInt64($m.Groups[1].Value, 16) }
    }
    if ($values.Count -lt 2) { throw 'Could not read power setting values.' }
    return [int]$values[$values.Count - 2]
}

function Get-RAPowerValue {
    param(
        [Parameter(Mandatory = $true)][string]$Scheme,
        [Parameter(Mandatory = $true)]$Definition
    )
    $key = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes\$Scheme\$($Definition.Subgroup)\$($Definition.Setting)"
    if (Test-Path -LiteralPath $key) {
        $item = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
        if ($item -and $null -ne $item.ACSettingIndex) { return [int]$item.ACSettingIndex }
    }
    $powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
    $output = @(& $powercfg /qh $Scheme $Definition.Subgroup $Definition.Setting)
    if ($LASTEXITCODE -ne 0) { throw "Could not read power setting $($Definition.Name)." }
    return ConvertFrom-RAPowerQuery -Lines ([string[]]$output)
}

function Set-RAPowerValue {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)][string]$Scheme,
        [Parameter(Mandatory = $true)]$Definition,
        [Parameter(Mandatory = $true)][int]$Value
    )
    if ($PSCmdlet.ShouldProcess("$Scheme / $($Definition.Name)", "Set AC power value to $Value")) {
        $powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
        Invoke-RANative -FilePath $powercfg -Arguments @('/setacvalueindex', $Scheme, $Definition.Subgroup, $Definition.Setting, [string]$Value)
    }
}

function Get-RABackupFiles {
    param([Parameter(Mandatory = $true)]$Config)
    if ((Get-RAKeyState -Config $Config) -ne 'Complete') {
        throw "Server keys are missing or incomplete in $($Config.DataDir)."
    }
    $files = @()
    foreach ($name in @('id_ed25519', 'id_ed25519.pub', 'db_v2.sqlite3', 'db_v2.sqlite3-wal', 'db_v2.sqlite3-shm', 'db_v2.sqlite3-journal')) {
        if (Test-Path -LiteralPath (Join-RAPath $Config.DataDir $name) -PathType Leaf) { $files += $name }
    }
    return $files
}

function Test-RAInsideGit {
    param([Parameter(Mandatory = $true)][string]$Path)
    $current = $Path.TrimEnd('\')
    while ($current) {
        if (Test-Path -LiteralPath ($current.TrimEnd('\') + '\.git')) { return $true }
        $index = $current.LastIndexOf('\')
        if ($index -le 2) {
            if ($current.Length -gt 3) {
                $root = $current.Substring(0, 3)
                if (Test-Path -LiteralPath ($root + '.git')) { return $true }
            }
            break
        }
        $current = $current.Substring(0, $index)
    }
    return $false
}

function Resolve-RABackupDestination {
    param(
        [Parameter(Mandatory = $true)]$Config,
        [Parameter(Mandatory = $true)][string]$Destination
    )
    $target = ConvertTo-RASafePath $Destination
    foreach ($protected in @($Config.InstallDir, $Config.DataDir)) {
        if ((Test-RAPathInside $target $protected) -or (Test-RAPathInside $protected $target)) {
            throw "Backup destination must be separate from the server directories: $target"
        }
    }
    if (Test-RAInsideGit -Path $target) { throw "Refusing to store server keys inside a git repository: $target" }
    $current = $target
    while ($current -and $current.Length -gt 3) {
        Assert-RANoReparsePoint -Path $current
        $index = $current.LastIndexOf('\')
        if ($index -le 2) { break }
        $current = $current.Substring(0, $index)
    }
    return $target
}

Export-ModuleMember -Function '*-RA*'
