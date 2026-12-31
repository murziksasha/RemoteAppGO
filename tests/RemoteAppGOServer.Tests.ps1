#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $script:RepoRoot = Split-Path -Parent $PSScriptRoot
    $script:ServerDir = Join-Path (Join-Path $script:RepoRoot 'scripts') 'server'
    $script:Module = Import-Module (Join-Path $script:ServerDir 'RemoteAppGOServer.psm1') -Force -PassThru
    $script:ModuleName = 'RemoteAppGOServer'

    # Stubs allow Windows-only commands to be mocked on Linux.
    & $script:Module {
        $windowsCommands = @(
            'Get-CimInstance', 'Get-NetAdapter', 'Get-NetFirewallRule', 'New-NetFirewallRule',
            'Set-NetFirewallRule', 'Disable-NetFirewallRule', 'Remove-NetFirewallRule',
            'Get-NetFirewallPortFilter', 'Get-NetFirewallApplicationFilter',
            'Get-NetFirewallAddressFilter', 'Get-NetFirewallInterfaceFilter',
            'Get-NetTCPConnection', 'Get-NetUDPEndpoint'
        )
        foreach ($command in $windowsCommands) {
            if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
Set-Item -Path "function:script:$command" -Value ([scriptblock]::Create(@'
[CmdletBinding()]
param(
    $Name, $DisplayName, $Group, $Direction, $Action, $Enabled, $Profile,
    $Protocol, $LocalPort, $Program, $InterfaceAlias, $RemoteAddress,
    $ClassName, $Filter, $State, $InputObject
)
process { throw 'Unexpected call to Windows command' }
'@))
                
            }
        }
    }

    function Get-TestRawConfig {
        Import-PowerShellDataFile -LiteralPath (Join-Path $script:ServerDir 'server.config.psd1')
    }
    function Get-TestConfig {
        param([hashtable]$Environment = @{})
        if (-not $Environment.ContainsKey('RENDEZVOUS_SERVER')) {
            $Environment.RENDEZVOUS_SERVER = 'remoteappgo-srv.unit-test.ts.net'
        }
        Resolve-RAConfig -Config (Get-TestRawConfig) -Environment $Environment -RequireRelay
    }
    function New-TestArchive {
        param([string]$Path, [string[]]$Names)
        Add-Type -AssemblyName System.IO.Compression
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::Open($Path, [IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($name in $Names) {
                $entry = $zip.CreateEntry($name)
                $writer = New-Object IO.StreamWriter($entry.Open())
                try { $writer.Write("content of $name") } finally { $writer.Dispose() }
            }
        }
        finally { $zip.Dispose() }
    }
}

AfterAll {
    Remove-Module RemoteAppGOServer -Force -ErrorAction SilentlyContinue
}

Describe 'Environment file parsing' {
    It 'reads values, comments, quotes and export prefixes' {
        $lines = @(
            '# comment', '',
            'MESH_VPN=tailscale',
            'export RENDEZVOUS_SERVER=server.test.ts.net # comment',
            'SERVER_INSTALL_DIR="C:\Program Files\RemoteAppGO" # comment',
            "SINGLE='a#b'",
            'EMPTY=',
            'EQUALS=abc=='
        )
        $result = ConvertFrom-RAEnvContent -Lines $lines
        $result.MESH_VPN | Should -Be 'tailscale'
        $result.RENDEZVOUS_SERVER | Should -Be 'server.test.ts.net'
        $result.SERVER_INSTALL_DIR | Should -Be 'C:\Program Files\RemoteAppGO'
        $result.SINGLE | Should -Be 'a#b'
        $result.EMPTY | Should -Be ''
        $result.EQUALS | Should -Be 'abc=='
    }

    It 'does not execute contents' {
        $value = '$(throw "executed")'
        $result = ConvertFrom-RAEnvContent -Lines @("X=$value")
        $result.X | Should -Be $value
    }

    It 'rejects malformed line: <Line>' -ForEach @(
        @{ Line = 'NO_EQUALS' },
        @{ Line = 'BAD KEY=1' },
        @{ Line = 'X="unterminated' },
        @{ Line = 'X="ok" trailing' }
    ) {
        { ConvertFrom-RAEnvContent -Lines @($Line) } | Should -Throw
    }

    It 'fails when an explicit environment file does not exist' {
        { Get-RAEnvFilePath -EnvFile (Join-Path $TestDrive 'missing.env') } | Should -Throw
    }
}

Describe 'Configuration' {
    It 'uses the default installation and data directories' {
        $c = Get-TestConfig
        $c.InstallDir | Should -Be 'C:\RemoteAppGO\server'
        $c.DataDir | Should -Be 'C:\RemoteAppGO\server\data'
        $c.BinDir | Should -Be 'C:\RemoteAppGO\server\bin'
        $c.LogDir | Should -Be 'C:\RemoteAppGO\server\logs'
    }

    It 'applies environment overrides' {
        $c = Get-TestConfig -Environment @{
            SERVER_INSTALL_DIR = 'D:\ServerData\App\'
            SERVER_DATA_DIR = 'E:\Keys'
            VPN_INTERFACE_ALIAS = 'My Tailscale'
        }
        $c.InstallDir | Should -Be 'D:\ServerData\App'
        $c.DataDir | Should -Be 'E:\Keys'
        $c.VpnInterfaceAlias | Should -Be 'My Tailscale'
    }

    It 'gives RelayHost priority over RELAY_SERVER and RENDEZVOUS_SERVER' {
        $raw = Get-TestRawConfig
        $environment = @{
            RENDEZVOUS_SERVER = 'first.test.ts.net'
            RELAY_SERVER = 'second.test.ts.net:21117'
        }
        (Resolve-RAConfig -Config $raw -Environment $environment -RequireRelay).RelayHost | Should -Be 'second.test.ts.net'
        (Resolve-RAConfig -Config $raw -Environment $environment -RelayHost 'third.test.ts.net' -RequireRelay).RelayHost | Should -Be 'third.test.ts.net'
        (Resolve-RAConfig -Config $raw -Environment @{ RENDEZVOUS_SERVER = 'First.Test.TS.net.' } -RequireRelay).RelayHost | Should -Be 'first.test.ts.net'
    }

    It 'loads an explicit environment file' {
        $file = Join-Path $TestDrive 'test.env'
        Set-Content -LiteralPath $file -Value 'RELAY_SERVER=loaded.test.ts.net:21117'
        (Get-RAConfig -EnvFile $file -RequireRelay).RelayHost | Should -Be 'loaded.test.ts.net'
    }

    It 'rejects unsafe server name <Name>' -ForEach @(
        @{ Name = '' },
        @{ Name = 'remoteappgo-srv.<tailnet>.ts.net' },
        @{ Name = 'remoteappgo-srv.example-tailnet.ts.net' },
        @{ Name = 'remoteappgo-srv' },
        @{ Name = '192.0.2.10' },
        @{ Name = '2001:db8::1' },
        @{ Name = 'bad name.test.ts.net' },
        @{ Name = '-bad.test.ts.net' }
    ) {
        { ConvertTo-RADnsName -Name $Name } | Should -Throw
    }

    It 'allows maintenance commands without a configured relay name' {
        $c = Resolve-RAConfig -Config (Get-TestRawConfig)
        $c.RelayHost | Should -BeNullOrEmpty
        { Resolve-RAConfig -Config (Get-TestRawConfig) -RequireRelay } | Should -Throw
    }

    It 'rejects unsafe path <Path>' -ForEach @(
        @{ Path = 'C:\' },
        @{ Path = 'relative\server' },
        @{ Path = 'C:\RemoteAppGO\..\Windows' },
        @{ Path = '\\host\share\server' },
        @{ Path = 'C:\Remote%TEMP%\server' },
        @{ Path = 'C:\RemoteAppGO\server.' }
    ) {
        { ConvertTo-RASafePath -Path $Path } | Should -Throw
    }

    It 'rejects overlapping data directory <Data>' -ForEach @(
        @{ Data = 'C:\RemoteAppGO' },
        @{ Data = 'C:\RemoteAppGO\server' },
        @{ Data = 'C:\RemoteAppGO\server\bin\data' },
        @{ Data = 'C:\RemoteAppGO\server\logs' }
    ) {
        { Get-TestConfig -Environment @{ SERVER_DATA_DIR = $Data } } | Should -Throw
    }

    It 'rejects downloads from another source' {
        $raw = Get-TestRawConfig
        $raw.Server.Url = 'https://example.com/server.zip'
        { Resolve-RAConfig -Config $raw } | Should -Throw '*official*'
    }

    It 'rejects an invalid checksum and unrestricted firewall addresses' {
        $raw = Get-TestRawConfig
        $raw.Server.Sha256 = '1234'
        { Resolve-RAConfig -Config $raw } | Should -Throw '*SHA256*'

        $raw = Get-TestRawConfig
        $raw.VpnRemoteAddresses = @('Any')
        { Resolve-RAConfig -Config $raw } | Should -Throw
    }

    It 'rejects inconsistent ports and unsupported VPN products' {
        $raw = Get-TestRawConfig
        $raw.Ports.Relay = 22000
        { Resolve-RAConfig -Config $raw } | Should -Throw '*consecutive*'
        { Resolve-RAConfig -Config (Get-TestRawConfig) -Environment @{ MESH_VPN = 'zerotier' } } | Should -Throw '*tailscale*'
    }

    It 'rejects a relay address with a different port' {
        { Get-TestConfig -Environment @{ RELAY_SERVER = 'server.test.ts.net:1234' } } | Should -Throw '*Relay port*'
    }
}

Describe 'Service definitions' {
    BeforeEach { $script:c = Get-TestConfig }

    It 'requires the server key for both components' {
        ((Get-RAServerArguments -Component hbbs -Config $script:c) -join ' ') |
            Should -Be '-p 21116 -k _ -r remoteappgo-srv.unit-test.ts.net:21117'
        ((Get-RAServerArguments -Component hbbr -Config $script:c) -join ' ') |
            Should -Be '-p 21117 -k _'
    }

    It 'generates a valid service definition for <Component>' -ForEach @(
        @{ Component = 'hbbs'; Service = 'RemoteAppGOHbbs' },
        @{ Component = 'hbbr'; Service = 'RemoteAppGOHbbr' }
    ) {
        [xml]$xml = New-RAServiceXml -Component $Component -Config $script:c
        $xml.service.id | Should -Be $Service
        $xml.service.executable | Should -Be "C:\RemoteAppGO\server\bin\$Component.exe"
        $xml.service.workingdirectory | Should -Be $script:c.DataDir
        $xml.service.startmode | Should -Be 'Automatic'
        $xml.service.logpath | Should -Be $script:c.LogDir
        $xml.service.log.mode | Should -Be 'roll-by-size'
        $xml.service.log.keepFiles | Should -Be '8'
        @($xml.service.onfailure).Count | Should -Be 3
        @($xml.service.onfailure | Where-Object { $_.action -ne 'restart' }).Count | Should -Be 0
    }

    It 'escapes XML characters in paths' {
        $c = Get-TestConfig -Environment @{ SERVER_INSTALL_DIR = 'C:\R&D\server' }
        [xml]$xml = New-RAServiceXml -Component hbbs -Config $c
        $xml.service.workingdirectory | Should -Be 'C:\R&D\server\data'
    }

    It 'detects services that belong to another installation' {
        Mock Get-CimInstance -ModuleName RemoteAppGOServer {
            [pscustomobject]@{ PathName = '"D:\Other\RemoteAppGOHbbs.exe"'; State = 'Running' }
        }
        { Get-RAOwnedService -Config $script:c -Name 'RemoteAppGOHbbs' } | Should -Throw '*does not belong*'

        Mock Get-CimInstance -ModuleName RemoteAppGOServer {
            [pscustomobject]@{ PathName = '"C:\RemoteAppGO\server\bin\RemoteAppGOHbbs.exe"'; State = 'Running' }
        }
        (Get-RAOwnedService -Config $script:c -Name 'RemoteAppGOHbbs').State | Should -Be 'Running'
    }
}

Describe 'Firewall rules' {
    BeforeEach { $script:c = Get-TestConfig }

    It 'opens only the required ports through Tailscale' {
        $rules = @(Get-RAFirewallDefinitions -Config $script:c)
        $rules.Count | Should -Be 3
        ($rules | Where-Object Protocol -eq 'TCP' | ForEach-Object { $_.LocalPort } | Sort-Object) -join ',' |
            Should -Be '21115,21116,21117'
        @($rules | Where-Object Protocol -eq 'UDP').Count | Should -Be 1
        ($rules | Where-Object Protocol -eq 'UDP').LocalPort | Should -Be '21116'
        foreach ($rule in $rules) {
            $rule.InterfaceAlias | Should -Be 'Tailscale'
            $rule.RemoteAddress -join ',' | Should -Be '100.64.0.0/10'
            $rule.Direction | Should -Be 'Inbound'
            $rule.Program | Should -Match '^C:\\RemoteAppGO\\server\\bin\\hbb[sr]\.exe$'
        }
    }

    It 'adds WebSocket ports only on request' {
        $rules = @(Get-RAFirewallDefinitions -Config $script:c -IncludeWebClient)
        $rules.Count | Should -Be 5
        @($rules | Where-Object Name -like '*-ws' | ForEach-Object { $_.LocalPort }) -join ',' | Should -Be '21118,21119'
    }

    Describe 'Applying rules with mocks' {
        BeforeEach {
            Mock Get-NetAdapter -ModuleName RemoteAppGOServer { [pscustomobject]@{ Name = 'Tailscale' } }
            Mock Get-NetFirewallRule -ModuleName RemoteAppGOServer { $null }
            Mock New-NetFirewallRule -ModuleName RemoteAppGOServer {}
            Mock Remove-NetFirewallRule -ModuleName RemoteAppGOServer {}
            Mock Test-RAFirewallRule -ModuleName RemoteAppGOServer { $true }
        }

        It 'leaves correct existing rules unchanged' {
            Set-RAFirewall -Config $script:c 6>$null
            Should -Invoke New-NetFirewallRule -ModuleName RemoteAppGOServer -Times 0 -Exactly
            Should -Invoke Remove-NetFirewallRule -ModuleName RemoteAppGOServer -Times 0 -Exactly
        }

        It 'creates missing rules' {
            $global:RATestFirewallChecks = @{}
            Mock Test-RAFirewallRule -ModuleName RemoteAppGOServer {
                $key = $Expected.Name
                if ($global:RATestFirewallChecks.ContainsKey($key)) { return $true }
                $global:RATestFirewallChecks[$key] = $true
                return $false
            }
            Set-RAFirewall -Config $script:c 6>$null
            Should -Invoke New-NetFirewallRule -ModuleName RemoteAppGOServer -Times 3 -Exactly
            Remove-Variable -Name RATestFirewallChecks -Scope Global
        }

        It 'makes no changes with WhatIf' {
            Set-RAFirewall -Config $script:c -WhatIf 6>$null 3>$null
            Mock Test-RAFirewallRule -ModuleName RemoteAppGOServer { $false }
            Set-RAFirewall -Config $script:c -WhatIf 6>$null 3>$null
            Should -Invoke New-NetFirewallRule -ModuleName RemoteAppGOServer -Times 0 -Exactly
        }

        It 'removes only existing managed rules' {
            Mock Get-NetFirewallRule -ModuleName RemoteAppGOServer {
                if ($Name -eq 'RemoteAppGO-Server-hbbs-tcp') {
                    [pscustomobject]@{ Name = $Name; Group = 'RemoteAppGO Server' }
                }
            }
            Set-RAFirewall -Config $script:c -Remove
            Should -Invoke Remove-NetFirewallRule -ModuleName RemoteAppGOServer -Times 1 -Exactly -ParameterFilter {
                $Name -eq 'RemoteAppGO-Server-hbbs-tcp'
            }
        }

        It 'refuses to change a foreign rule with the same name' {
            Mock Get-NetFirewallRule -ModuleName RemoteAppGOServer {
                [pscustomobject]@{ Name = $Name; Group = 'Other' }
            }
            { Set-RAFirewall -Config $script:c -Remove } | Should -Throw '*does not belong*'
            Should -Invoke Remove-NetFirewallRule -ModuleName RemoteAppGOServer -Times 0 -Exactly
        }

        It 'refuses to create rules when the VPN adapter is missing' {
            Mock Get-NetAdapter -ModuleName RemoteAppGOServer { $null }
            { Set-RAFirewall -Config $script:c } | Should -Throw '*not found*'
            Should -Invoke New-NetFirewallRule -ModuleName RemoteAppGOServer -Times 0 -Exactly
        }
    }
}

Describe 'Downloads and archives' {
    BeforeEach {
        $script:source = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $script:target = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $script:source, $script:target)
        $script:file = Join-Path $script:source 'package.zip'
        Set-Content -LiteralPath $script:file -Value 'test package'
        $script:package = @{
            AssetName = 'package.zip'
            Url = 'https://example.invalid/package.zip'
            Sha256 = (Get-FileHash -LiteralPath $script:file -Algorithm SHA256).Hash.ToLowerInvariant()
        }
    }

    It 'accepts a verified local package' {
        $saved = Save-RADownload -Package $script:package -Directory $script:target -SourceDirectory $script:source
        Test-Path -LiteralPath $saved | Should -BeTrue
    }

    It 'deletes a package whose checksum does not match' {
        $script:package.Sha256 = '0' * 64
        { Save-RADownload -Package $script:package -Directory $script:target -SourceDirectory $script:source } |
            Should -Throw '*SHA256 mismatch*'
        Test-Path -LiteralPath (Join-Path $script:target 'package.zip') | Should -BeFalse
    }

    It 'verifies a downloaded package' {
        $global:RATestDownload = $script:file
        Mock Invoke-WebRequest -ModuleName RemoteAppGOServer {
            param($UseBasicParsing, $Uri, $OutFile, $ErrorAction)
            [IO.File]::Copy($global:RATestDownload, $OutFile, $true)
        }
        $saved = Save-RADownload -Package $script:package -Directory $script:target
        Remove-Variable -Name RATestDownload -Scope Global
        Test-Path -LiteralPath $saved | Should -BeTrue
        Should -Invoke Invoke-WebRequest -ModuleName RemoteAppGOServer -Times 1 -Exactly
    }

    It 'extracts only hbbs and hbbr' {
        $archive = Join-Path $script:source 'server.zip'
        New-TestArchive -Path $archive -Names @('x86_64/hbbs.exe', 'x86_64/hbbr.exe', 'x86_64/RustDeskServer.Setup.exe', '../outside.exe')
        $result = Expand-RAServerArchive -Archive $archive -Directory $script:target
        Test-Path -LiteralPath $result.hbbs | Should -BeTrue
        Test-Path -LiteralPath $result.hbbr | Should -BeTrue
        @(Get-ChildItem -LiteralPath $script:target).Count | Should -Be 2
    }

    It 'fails if the archive does not contain both servers' {
        $archive = Join-Path $script:source 'incomplete.zip'
        New-TestArchive -Path $archive -Names @('x86_64/hbbs.exe')
        { Expand-RAServerArchive -Archive $archive -Directory $script:target } | Should -Throw '*hbbr.exe*'
    }
}

Describe 'Ports, power and backups' {
    BeforeEach { $script:c = Get-TestConfig }

    It 'detects a port occupied by another process' {
        Mock Get-RAPortListeners -ModuleName RemoteAppGOServer {
            [pscustomobject]@{ Protocol = 'TCP'; Port = 21116; ProcessId = 123 }
        }
        Mock Get-RAProcessPath -ModuleName RemoteAppGOServer { 'C:\Other\app.exe' }
        { Assert-RAPortsAvailable -Config $script:c } | Should -Throw '*another process*'

        Mock Get-RAProcessPath -ModuleName RemoteAppGOServer { 'C:\RemoteAppGO\server\bin\hbbs.exe' }
        { Assert-RAPortsAvailable -Config $script:c } | Should -Not -Throw
    }

    It 'reads the AC value from localized power settings output' {
        $lines = @(
            'Minimum: 0x00000000',
            'Maximum: 0xffffffff',
            'Increment: 0x00000001',
            'AC index: 0x00000708',
            'DC index: 0x0000012c'
        )
        ConvertFrom-RAPowerQuery -Lines $lines | Should -Be 1800
        { ConvertFrom-RAPowerQuery -Lines @('nothing') } | Should -Throw
    }

    It 'refuses backup destinations that overlap the server' -ForEach @(
        @{ Destination = 'C:\RemoteAppGO\server\backup' },
        @{ Destination = 'C:\RemoteAppGO\server' },
        @{ Destination = 'C:\RemoteAppGO' }
    ) {
        { Resolve-RABackupDestination -Config $script:c -Destination $Destination } | Should -Throw '*separate*'
    }

    It 'refuses a backup destination inside a git repository' {
        Mock Test-RAInsideGit -ModuleName RemoteAppGOServer { $true }
        { Resolve-RABackupDestination -Config $script:c -Destination 'D:\repo\backup' } | Should -Throw '*git*'
    }

    It 'accepts a separate backup destination' {
        Mock Test-RAInsideGit -ModuleName RemoteAppGOServer { $false }
        Resolve-RABackupDestination -Config $script:c -Destination 'E:\RemoteAppGO-Backup' |
            Should -Be 'E:\RemoteAppGO-Backup'
    }

    It 'reports missing, recent and old backups' {
        Mock Test-Path -ModuleName RemoteAppGOServer { $false }
        Test-RABackupAge -Config $script:c | Should -Match 'No backup'

        Mock Test-Path -ModuleName RemoteAppGOServer { $true }
        Mock Get-Content -ModuleName RemoteAppGOServer { '2026-12-30T10:00:00.0000000Z' }
        $now = [datetime]::SpecifyKind([datetime]'2026-12-31T10:00:00', [DateTimeKind]::Utc)
        Test-RABackupAge -Config $script:c -Now $now | Should -BeNullOrEmpty
        Test-RABackupAge -Config $script:c -Now $now.AddDays(40) | Should -Match 'days ago'
    }

    It 'includes database journal files in a backup' {
        Mock Get-RAKeyState -ModuleName RemoteAppGOServer { 'Complete' }
        Mock Test-Path -ModuleName RemoteAppGOServer {
            $LiteralPath -like '*id_ed25519*' -or $LiteralPath -like '*db_v2.sqlite3' -or $LiteralPath -like '*-wal'
        }
        (Get-RABackupFiles -Config $script:c) -join ',' |
            Should -Be 'id_ed25519,id_ed25519.pub,db_v2.sqlite3,db_v2.sqlite3-wal'
    }
}

Describe 'Self-contained server scripts' {
    It 'has help and supports WhatIf where required: <Name>' -ForEach @(
        @{ Name = 'Install-RemoteAppGOServer.ps1'; Changes = $true },
        @{ Name = 'Set-RemoteAppGOFirewall.ps1'; Changes = $true },
        @{ Name = 'Set-RemoteAppGOPower.ps1'; Changes = $true },
        @{ Name = 'Backup-RemoteAppGOKeys.ps1'; Changes = $true },
        @{ Name = 'Uninstall-RemoteAppGOServer.ps1'; Changes = $true },
        @{ Name = 'Test-RemoteAppGOServer.ps1'; Changes = $false }
    ) {
        $path = Join-Path $script:ServerDir $Name
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        @($errors).Count | Should -Be 0
        $ast.GetHelpContent().Synopsis | Should -Not -BeNullOrEmpty
        $content = [IO.File]::ReadAllText($path)
        $content.Contains('SupportsShouldProcess = $true') | Should -Be $Changes
        $content | Should -Match 'Assert-RAAdmin'
    }

    It 'contains only ASCII and no dependency on the development PC' {
        foreach ($file in @(Get-ChildItem -LiteralPath $script:ServerDir -File | Where-Object { $_.Extension -in '.ps1', '.psm1', '.psd1' })) {
            $bytes = [IO.File]::ReadAllBytes($file.FullName)
            @($bytes | Where-Object { $_ -gt 127 }).Count | Should -Be 0 -Because "$($file.Name) must be readable by Windows PowerShell 5.1"
            $content = [IO.File]::ReadAllText($file.FullName)
            $content | Should -Not -Match 'SashaDesktopPC|SSD PROJECT|\b(cargo|flutter|npm|git\.exe)\b'
        }
    }

    It 'runs from a separately copied folder' {
        $copy = Join-Path (Join-Path (Join-Path $TestDrive 'standalone') 'only') 'copy'
        [void](New-Item -ItemType Directory -Path $copy -Force)
        Get-ChildItem -LiteralPath $script:ServerDir -File | Copy-Item -Destination $copy
        Set-Content -LiteralPath (Join-Path $copy '.env') -Value 'RENDEZVOUS_SERVER=copied.test.ts.net'
        $shell = (Get-Process -Id $PID).Path
        $modulePath = Join-Path $copy 'RemoteAppGOServer.psm1'
        $command = 'Import-Module ''' + $modulePath + ''' -Force; (Get-RAConfig -RequireRelay).RelayHost'
        $output = & $shell -NoProfile -Command $command
        $LASTEXITCODE | Should -Be 0
        ($output -join '').Trim() | Should -Be 'copied.test.ts.net'
    }
}
