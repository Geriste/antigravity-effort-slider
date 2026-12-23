param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('install', 'upgrade', 'repair-shortcuts', 'status', 'set-port', 'uninstall')]
    [string]$Action,

    [int]$Port = 9229,
    [string]$SourcePluginDir = '',
    [string]$InstallRoot = '',
    [string[]]$ShortcutPaths = @()
)

$ErrorActionPreference = 'Stop'

$PluginDirName = 'antigravity-effort-slider'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir

if (-not $SourcePluginDir) {
    $candidate = Join-Path $RepoRoot 'plugin'
    if (Test-Path (Join-Path $candidate 'plugin.json')) {
        $SourcePluginDir = $candidate
    } elseif (Test-Path (Join-Path $RepoRoot 'plugin.json')) {
        $SourcePluginDir = $RepoRoot
    }
}

if (-not $InstallRoot) {
    $InstallRoot = Join-Path $env:USERPROFILE (".gemini\config\plugins\" + $PluginDirName)
}

if (-not $ShortcutPaths -or $ShortcutPaths.Count -eq 0) {
    $ShortcutPaths = @(
        (Join-Path $env:USERPROFILE 'Desktop\Antigravity.lnk'),
        (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Antigravity.lnk')
    )
}

$ConfigPath = Join-Path $InstallRoot 'config.json'
$BackupDir = Join-Path $InstallRoot 'backups'
$StatusFile = Join-Path $InstallRoot 'runtime-status.json'

function Read-PluginConfig {
    if (Test-Path $ConfigPath) {
        try {
            return (Get-Content -Path $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json)
        } catch { }
    }
    return [pscustomobject]@{
        cdpHost        = '127.0.0.1'
        cdpPort        = 9229
        pollIntervalMs = 2500
    }
}

function Save-PluginConfig {
    param($Cfg)
    if (-not (Test-Path $InstallRoot)) {
        New-Item -ItemType Directory -Path $InstallRoot -Force | Out-Null
    }
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $json = $Cfg | ConvertTo-Json -Depth 4
    [System.IO.File]::WriteAllText($ConfigPath, $json + "`r`n", $utf8NoBom)
}

function Test-LoopbackPort {
    param([int]$TargetPort, [int]$TimeoutMs = 250)
    $client = $null
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $iar = $client.BeginConnect('127.0.0.1', $TargetPort, $null, $null)
        $ok = $iar.AsyncWaitHandle.WaitOne($TimeoutMs, $false)
        if ($ok -and $client.Connected) {
            $client.EndConnect($iar)
            return $true
        }
        return $false
    } catch {
        return $false
    } finally {
        if ($client) { $client.Close() }
    }
}

function Strip-CdpFlags {
    param([string]$ArgStr)
    if (-not $ArgStr) { return '' }
    $clean = [regex]::Replace($ArgStr, '\s*"?--remote-debugging-port=\d+"?', '')
    $clean = [regex]::Replace($clean, '\s*"?--remote-debugging-address=[^\s"]+"?', '')
    return $clean.Trim()
}

function Get-BackupKey {
    param([string]$LnkPath, [int]$Idx)
    $lower = $LnkPath.ToLowerInvariant()
    if ($lower -like '*desktop*') { return 'desktop' }
    if ($lower -like '*start menu*') { return 'startmenu' }
    return "shortcut-$Idx"
}

function Append-CdpToShortcuts {
    param([int]$CdpPort)
    if (-not (Test-Path $BackupDir)) {
        New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
    }
    $ws = New-Object -ComObject WScript.Shell
    $results = @()

    for ($i = 0; $i -lt $ShortcutPaths.Count; $i++) {
        $lnkPath = $ShortcutPaths[$i]
        if (-not (Test-Path $lnkPath)) { continue }

        $item = Get-Item -Path $lnkPath
        $wasReadOnly = $item.IsReadOnly
        $sc = $ws.CreateShortcut($lnkPath)
        $origArgs = [string]$sc.Arguments
        $alreadyHasCdp = $origArgs -match '--remote-debugging-port='

        $key = Get-BackupKey -LnkPath $lnkPath -Idx $i
        $bakPath = Join-Path $BackupDir ("Antigravity-" + $key + ".lnk.bak")
        if ((-not (Test-Path $bakPath)) -and (-not $alreadyHasCdp)) {
            Copy-Item -Path $lnkPath -Destination $bakPath -Force
        }

        $baseArgs = Strip-CdpFlags -ArgStr $origArgs
        $cdpFlags = "--remote-debugging-port=$CdpPort --remote-debugging-address=127.0.0.1"
        $newArgs = if ($baseArgs) { "$baseArgs $cdpFlags" } else { $cdpFlags }

        if ($wasReadOnly) { $item.IsReadOnly = $false }
        $sc.Arguments = $newArgs
        $sc.Save()
        if ($wasReadOnly) { $item.IsReadOnly = $true }

        $results += [pscustomobject]@{
            path      = $lnkPath
            target    = $sc.TargetPath
            arguments = $newArgs
            backedUp  = (Test-Path $bakPath)
            readOnly  = $wasReadOnly
        }
    }
    return $results
}

function Restore-Shortcuts {
    $ws = New-Object -ComObject WScript.Shell
    $results = @()

    for ($i = 0; $i -lt $ShortcutPaths.Count; $i++) {
        $lnkPath = $ShortcutPaths[$i]
        $key = Get-BackupKey -LnkPath $lnkPath -Idx $i
        $bakPath = Join-Path $BackupDir ("Antigravity-" + $key + ".lnk.bak")

        if (Test-Path $lnkPath) {
            $item = Get-Item -Path $lnkPath
            $wasReadOnly = $item.IsReadOnly
            if ($wasReadOnly) { $item.IsReadOnly = $false }

            if (Test-Path $bakPath) {
                Copy-Item -Path $bakPath -Destination $lnkPath -Force
                $sc = $ws.CreateShortcut($lnkPath)
                if ($wasReadOnly) { (Get-Item -Path $lnkPath).IsReadOnly = $true }
                $results += [pscustomobject]@{
                    path      = $lnkPath
                    method    = 'backup'
                    arguments = [string]$sc.Arguments
                }
            } else {
                $sc = $ws.CreateShortcut($lnkPath)
                $cleaned = Strip-CdpFlags -ArgStr ([string]$sc.Arguments)
                $sc.Arguments = $cleaned
                $sc.Save()
                if ($wasReadOnly) { $item.IsReadOnly = $true }
                $results += [pscustomobject]@{
                    path      = $lnkPath
                    method    = 'stripped-flags'
                    arguments = $cleaned
                }
            }
        }
    }
    return $results
}

function Copy-PluginPayload {
    if (-not $SourcePluginDir -or -not (Test-Path (Join-Path $SourcePluginDir 'plugin.json'))) {
        throw "Plugin payload not found. Run build first (expected plugin/plugin.json)."
    }
    $bundlePath = Join-Path $SourcePluginDir 'sidecars\effort_injector\client-bundle.js'
    if (-not (Test-Path $bundlePath)) {
        throw "Missing built client bundle: $bundlePath. Run build first."
    }

    if (-not (Test-Path $InstallRoot)) {
        New-Item -ItemType Directory -Path $InstallRoot -Force | Out-Null
    }

    # Overwrite plugin files in place while preserving config.json, backups/, and locked running sidecar CWD
    $items = Get-ChildItem -Path $SourcePluginDir -Force
    foreach ($entry in $items) {
        if ($entry.Name -in @('config.json', 'user-settings.json', 'backups', 'runtime-status.json')) { continue }
        $dest = Join-Path $InstallRoot $entry.Name
        if ($entry.PSIsContainer) {
            if (-not (Test-Path $dest)) {
                New-Item -ItemType Directory -Path $dest -Force | Out-Null
            }
            $files = Get-ChildItem -Path $entry.FullName -Recurse -Force
            foreach ($f in $files) {
                $rel = $f.FullName.Substring($entry.FullName.Length).TrimStart('\', '/')
                $targetPath = Join-Path $dest $rel
                if ($f.PSIsContainer) {
                    if (-not (Test-Path $targetPath)) { New-Item -ItemType Directory -Path $targetPath -Force | Out-Null }
                } else {
                    $parent = Split-Path -Parent $targetPath
                    if (-not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
                    Copy-Item -Path $f.FullName -Destination $targetPath -Force
                }
            }
        } else {
            Copy-Item -Path $entry.FullName -Destination $dest -Force
        }
    }
}

switch ($Action) {
    { $_ -in @('install', 'upgrade') } {
        if ($Port -lt 1024 -or $Port -gt 65535) { throw "Invalid CDP port: $Port" }
        $cfg = Read-PluginConfig
        if ($PSBoundParameters.ContainsKey('Port')) {
            $cfg.cdpPort = $Port
        }
        $cfg.cdpHost = '127.0.0.1'

        Copy-PluginPayload
        Save-PluginConfig -Cfg $cfg
        $shortcuts = Append-CdpToShortcuts -CdpPort $cfg.cdpPort

        [pscustomobject]@{
            ok          = $true
            action      = $Action
            installRoot = $InstallRoot
            cdpAddress  = "127.0.0.1:$($cfg.cdpPort)"
            shortcuts   = $shortcuts
            nextStep    = 'Restart Antigravity and enable antigravity-effort-slider in Plugins UI.'
        } | ConvertTo-Json -Depth 5
    }

    'repair-shortcuts' {
        $cfg = Read-PluginConfig
        $shortcuts = Append-CdpToShortcuts -CdpPort $cfg.cdpPort
        [pscustomobject]@{
            ok         = $true
            action     = 'repair-shortcuts'
            cdpAddress = "127.0.0.1:$($cfg.cdpPort)"
            shortcuts  = $shortcuts
        } | ConvertTo-Json -Depth 5
    }

    'set-port' {
        if ($Port -lt 1024 -or $Port -gt 65535) { throw "Invalid CDP port: $Port" }
        $cfg = Read-PluginConfig
        $cfg.cdpPort = $Port
        $cfg.cdpHost = '127.0.0.1'
        Save-PluginConfig -Cfg $cfg
        $shortcuts = Append-CdpToShortcuts -CdpPort $cfg.cdpPort
        [pscustomobject]@{
            ok         = $true
            action     = 'set-port'
            cdpAddress = "127.0.0.1:$($cfg.cdpPort)"
            shortcuts  = $shortcuts
        } | ConvertTo-Json -Depth 5
    }

    'status' {
        $installed = Test-Path (Join-Path $InstallRoot 'plugin.json')
        $cfg = Read-PluginConfig
        $ws = New-Object -ComObject WScript.Shell
        $scInfo = @()
        foreach ($p in $ShortcutPaths) {
            if (Test-Path $p) {
                $sc = $ws.CreateShortcut($p)
                $scInfo += [pscustomobject]@{
                    path      = $p
                    target    = $sc.TargetPath
                    arguments = [string]$sc.Arguments
                    hasCdp    = ([string]$sc.Arguments -match "--remote-debugging-port=$($cfg.cdpPort)")
                }
            }
        }
        $runtime = $null
        if (Test-Path $StatusFile) {
            try { $runtime = Get-Content -Path $StatusFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
        }
        [pscustomobject]@{
            installed        = $installed
            installRoot      = $InstallRoot
            cdpAddress       = "127.0.0.1:$($cfg.cdpPort)"
            cdpPortListening = (Test-LoopbackPort -TargetPort $cfg.cdpPort)
            shortcuts        = $scInfo
            runtimeStatus    = $runtime
        } | ConvertTo-Json -Depth 5
    }

    'uninstall' {
        $restored = Restore-Shortcuts
        $removed = $false
        if (Test-Path $InstallRoot) {
            Remove-Item -Path $InstallRoot -Recurse -Force
            $removed = $true
        }
        [pscustomobject]@{
            ok          = $true
            action      = 'uninstall'
            removedDir  = $removed
            installRoot = $InstallRoot
            shortcuts   = $restored
        } | ConvertTo-Json -Depth 5
    }
}
