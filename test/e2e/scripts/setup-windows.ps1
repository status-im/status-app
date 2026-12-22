param(
    [Parameter(Position = 0)]
    [string]$PluginsDir
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
Set-Location $Root

function Fail([string]$Message) {
    [Console]::Error.WriteLine("setup: $Message")
    exit 1
}

function Ensure-Uv {
    $bin = Join-Path $env:USERPROFILE '.local\bin'
    $env:Path = "$bin;$env:Path"
    if (Get-Command uv -ErrorAction SilentlyContinue) { return }
    irm https://astral.sh/uv/install.ps1 | iex
    $env:Path = "$bin;$env:Path"
    if (-not (Get-Command uv -ErrorAction SilentlyContinue)) { Fail 'uv was not installed' }
}

function Is-Squish([string]$Path) {
    if ($Path -match 'squish') { return $true }
    return (& $Path -c 'import sys; print(sys.base_prefix)') -match 'squish'
}

function Get-Python314 {
    foreach ($candidate in @(
            $(if (Get-Command py -ErrorAction SilentlyContinue) { try { (py -3.14 -c 'import sys; print(sys.executable)').Trim() } catch { $null } }),
            $(if (Get-Command python3.14 -ErrorAction SilentlyContinue) { (Get-Command python3.14).Source })
        )) {
        if (-not $candidate -or -not (Test-Path $candidate) -or (Is-Squish $candidate)) { continue }
        if ((& $candidate -c 'import sys; print("%d.%d" % sys.version_info[:2])') -eq '3.14') {
            return $candidate
        }
    }
    Ensure-Uv
    uv python install 3.14
    $found = (uv python find 3.14).Trim()
    if (-not $found -or (Is-Squish $found)) { Fail "Python 3.14 is not usable: $found" }
    return $found
}

# Downloads the plugin from the release that inspector\versions.env names, as inspector/download-plugin.sh does.
function Get-ReleasedPlugin([string]$OutDir) {
    $inspector = Join-Path $PSScriptRoot 'inspector'
    $versions = @{}
    Get-Content (Join-Path $inspector 'versions.env') | Where-Object { $_ -match '^(\w+)=(.*)$' } |
        ForEach-Object { $versions[$Matches[1]] = $Matches[2].Trim() }
    $asset = "qmlinspector-qt$($versions.QT_VERSION)-windows-x86_64.dll"
    $line = Get-Content (Join-Path $inspector 'plugin.sha256') |
        Where-Object { ($_.Trim() -split '\s+')[1] -eq $asset } | Select-Object -First 1
    if (-not $line) { Fail "no checksum for $asset in inspector\plugin.sha256" }
    $sum = ($line.Trim() -split '\s+')[0]
    $dir = Join-Path $OutDir 'plugins\generic'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $file = Join-Path $dir 'qmlinspector.dll'
    Invoke-WebRequest -UseBasicParsing -OutFile $file `
        -Uri "https://github.com/status-im/status-qml-inspector/releases/download/$($versions.PLUGIN_RELEASE)/$asset"
    if ((Get-FileHash $file -Algorithm SHA256).Hash -ne $sum) { Fail "wrong checksum of $asset" }
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Fail 'install git' }

$python = Get-Python314
$out = if ($env:SETUP_PLUGIN_OUT) { $env:SETUP_PLUGIN_OUT } else { Join-Path $env:LOCALAPPDATA 'status-e2e-qt\qmlinspector' }
# The plugin comes from its release. It is built from source, with Visual Studio and CMake,
# for your own checkout of it (PLUGIN_SRC) and for an app that runs on your own Qt (QT_PREFIX).
if ($env:PLUGIN_SRC -or $env:QT_PREFIX) {
    $env:SETUP_PYTHON = $python
    & (Join-Path $PSScriptRoot 'inspector\build-plugin-windows.ps1') $out
} else {
    Get-ReleasedPlugin $out
}

Ensure-Uv
if (Test-Path (Join-Path $Root '.venv')) { Remove-Item -Recurse -Force (Join-Path $Root '.venv') }
uv venv --python $python .venv
uv pip install --python .\.venv\Scripts\python.exe -r requirements.txt

$plugins = if ($PluginsDir) { $PluginsDir } else { Join-Path $out 'plugins' }
& .\.venv\Scripts\python.exe .\scripts\lib\record_plugins.py $plugins

$dotenv = Join-Path $Root '.env'
$example = Join-Path $Root '.env.example'
if (-not (Test-Path $dotenv)) {
    Copy-Item $example $dotenv
    [Console]::Error.WriteLine('setup: created .env from .env.example')
}
foreach ($key in @('E2E_LOCAL_WAKU_FLEET', 'WALLET_TEST_USER_SEED')) {
    if (-not (Select-String -Path $dotenv -Pattern "^${key}=" -Quiet)) {
        $line = (Select-String -Path $example -Pattern "^${key}=" | Select-Object -First 1).Line
        if ($line) {
            $raw = Get-Content -Raw $dotenv
            if ($raw.Length -gt 0 -and -not $raw.EndsWith("`n") -and -not $raw.EndsWith("`r`n")) {
                [System.IO.File]::AppendAllText($dotenv, [Environment]::NewLine)
            }
            Add-Content -Path $dotenv -Value $line
            [Console]::Error.WriteLine("setup: added $key to .env")
        } else {
            [Console]::Error.WriteLine("setup: add ${key}= to .env")
        }
    }
}
if (-not (Select-String -Path $dotenv -Pattern '^WALLET_TEST_USER_SEED=.+$' -Quiet)) {
    [Console]::Error.WriteLine('setup: set WALLET_TEST_USER_SEED in .env (Jenkins credential wallet-test-user-seed)')
}

if ($env:E2E_SKIP_WAKU_FLEET -eq '1') {
    [Console]::Error.WriteLine('setup: skipping local Waku fleet')
} else {
    # In its own process: the script exits when the fleet cannot start.
    & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $PSScriptRoot 'start-waku-fleet-windows.ps1') `
        -Python (Join-Path $Root '.venv\Scripts\python.exe')
    if ($LASTEXITCODE -ne 0) {
        [Console]::Error.WriteLine('setup: no local Waku fleet; the tests with two instances need it')
    }
}

Write-Output "setup: activate with: .\.venv\Scripts\Activate.ps1"
Write-Output "setup: INSPECTOR_PLUGINS=$plugins"