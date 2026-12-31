@{
    # Pinned downloads. Update version, URL and SHA256 together.
    # SHA256 values are the digest fields published by the GitHub Releases API
    # and were recomputed from the downloaded files on 2026-12-31.
    Server = @{
        Version = '1.1.16'
        AssetName = 'rustdesk-server-windows-x86_64-unsigned.zip'
        Url = 'https://github.com/rustdesk/rustdesk-server/releases/download/1.1.16/rustdesk-server-windows-x86_64-unsigned.zip'
        Sha256 = 'b865a3a62fc8755b45480c508f1c4871c3338590408dda8c58c7e9c373b7adb0'
        ArchivePrefix = 'x86_64/'
    }
    Wrapper = @{
        Version = '2.15.0'
        AssetName = 'WinSW.NET462.exe'
        Url = 'https://github.com/winsw/winsw/releases/download/v2.15.0/WinSW.NET462.exe'
        Sha256 = 'ebe20e08107b2bb0b27125d22aee432018b1a55f33fb2f4d9acc678328d0515b'
    }

    InstallDir = 'C:\RemoteAppGO\server'
    # Empty means <InstallDir>\data.
    DataDir = ''

    HbbsService = 'RemoteAppGOHbbs'
    HbbrService = 'RemoteAppGOHbbr'

    Ports = @{
        NatTest = 21115
        Id = 21116
        Relay = 21117
        IdWebSocket = 21118
        RelayWebSocket = 21119
    }

    # Full MagicDNS name. Set RENDEZVOUS_SERVER / RELAY_SERVER in .env
    # or pass -RelayHost to the scripts.
    RelayHost = 'remoteappgo-srv.<tailnet>.ts.net'

    VpnInterfaceAlias = 'Tailscale'
    VpnRemoteAddresses = @('100.64.0.0/10')

    LogSizeKB = 10240
    LogKeepFiles = 8
    StartTimeoutSeconds = 45
    BackupReminderDays = 30
}
