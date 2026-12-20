# Starts the local Functions emulator, Owner API, sync runner, and Flutter Owner app.
# The sync runner always dry-runs first and needs explicit LIVE approval after a clean check.
# Run from this folder with: powershell -ExecutionPolicy Bypass -File .\start-demo.ps1
# Set CLINCH_FIREBASE_API_KEY and CLINCH_OWNER_EMAIL in the invoking environment first.
# The API key is passed to the app from the environment; this script never prints or saves it.
param(
    [switch]$Stop,
    [ValidateSet('Functions', 'Api', 'Sync', 'Owner')]
    [string]$Worker
)

$ErrorActionPreference = 'Stop'
$websiteDir = Join-Path $PSScriptRoot 'website'
$windowsAppDir = Join-Path $PSScriptRoot 'windows-app'
$backendDir = Join-Path $windowsAppDir 'backend'
$databasePath = Join-Path $backendDir 'data\clinch-live.sqlite'
$pidFile = Join-Path $env:TEMP 'clinch-demo-processes.json'

# Stop only saved launcher windows and the processes descended from them.
if ($Stop) {
    if (-not (Test-Path -LiteralPath $pidFile)) {
        Write-Host 'No Clinch demo process list was found.'
        exit 0
    }

    $saved = Get-Content -LiteralPath $pidFile -Raw | ConvertFrom-Json
    $processRecords = @($saved.Processes)
    $processTable = @(Get-CimInstance Win32_Process | Select-Object ProcessId, ParentProcessId)
    $ownedPids = @{}
    $failedToStop = $false

    foreach ($record in $processRecords) {
        $rootId = [int]$record.Id
        $root = Get-Process -Id $rootId -ErrorAction SilentlyContinue
        if (-not $root) {
            continue
        }

        $savedStart = [DateTime]::Parse($record.StartTime).ToUniversalTime()
        if ([Math]::Abs(($root.StartTime.ToUniversalTime() - $savedStart).TotalSeconds) -gt 2) {
            Write-Warning "PID $rootId has been reused; leaving it untouched."
            continue
        }

        $queue = New-Object System.Collections.Queue
        $queue.Enqueue([pscustomobject]@{ Id = $rootId; Depth = 0 })

        while ($queue.Count -gt 0) {
            $item = $queue.Dequeue()
            if ($ownedPids.ContainsKey($item.Id) -and $ownedPids[$item.Id] -ge $item.Depth) {
                continue
            }
            $ownedPids[$item.Id] = $item.Depth

            foreach ($child in $processTable | Where-Object { [int]$_.ParentProcessId -eq $item.Id }) {
                $queue.Enqueue([pscustomobject]@{
                    Id = [int]$child.ProcessId
                    Depth = $item.Depth + 1
                })
            }
        }
    }

    foreach ($entry in ($ownedPids.GetEnumerator() | Sort-Object Value -Descending)) {
        $processId = [int]$entry.Key
        if (-not (Get-Process -Id $processId -ErrorAction SilentlyContinue)) {
            continue
        }
        try {
            Stop-Process -Id $processId -Force -ErrorAction Stop
            Write-Host "Stopped launcher-owned PID $processId."
        }
        catch {
            Write-Warning "Could not stop launcher-owned PID ${processId}: $($_.Exception.Message)"
            $failedToStop = $true
        }
    }

    if (-not $failedToStop) {
        Remove-Item -LiteralPath $pidFile -Force
    }
    exit 0
}

# Worker mode runs one documented command in its own persistent PowerShell window.
if ($Worker) {
    $env:ComSpec = "$env:SystemRoot\System32\cmd.exe"

    switch ($Worker) {
        'Functions' {
            $host.UI.RawUI.WindowTitle = 'Clinch Demo - Functions Emulator'
            $env:FUNCTIONS_DISCOVERY_TIMEOUT = '30'
            Set-Location -LiteralPath $websiteDir
            if (-not (Test-Path -LiteralPath 'functions\node_modules\firebase-functions')) {
                Set-Location -LiteralPath (Join-Path $websiteDir 'functions')
                npm install
                if ($LASTEXITCODE -ne 0) {
                    Write-Host 'Functions dependency installation failed.'
                    return
                }
                Set-Location -LiteralPath $websiteDir
            }
            # Allow for cold Windows startup while Firebase discovers the Functions.
            # The Functions-only config avoids the Emulator UI port 4000 collision.
            firebase emulators:start --only functions --config firebase.functions-emulator.json
        }
        'Api' {
            $host.UI.RawUI.WindowTitle = 'Clinch Demo - Windows Node API'
            Set-Location -LiteralPath $backendDir
            Remove-Item Env:FIREBASE_AUTH_EMULATOR_HOST -ErrorAction SilentlyContinue
            Remove-Item Env:FIRESTORE_EMULATOR_HOST -ErrorAction SilentlyContinue
            $env:GOOGLE_CLOUD_PROJECT = 'clinch-demo'
            $env:CLINCH_AUTH_PROVIDER = 'firebase'
            $env:CLINCH_DB = $databasePath
            $env:CLINCH_PORT = '8788'
            node server\main.mjs
        }
        'Sync' {
            $host.UI.RawUI.WindowTitle = 'Clinch Demo - Website and Owner Sync'
            Set-Location -LiteralPath $backendDir
            Remove-Item Env:FIREBASE_AUTH_EMULATOR_HOST -ErrorAction SilentlyContinue
            Remove-Item Env:FIRESTORE_EMULATOR_HOST -ErrorAction SilentlyContinue
            $env:CLINCH_DB = $databasePath
            Remove-Item Env:CLINCH_SYNC_LIVE -ErrorAction SilentlyContinue
            Remove-Item Env:CLINCH_SYNC_ONCE -ErrorAction SilentlyContinue
            if (-not (Test-Path -LiteralPath 'node_modules\firebase-admin')) {
                npm install
                if ($LASTEXITCODE -ne 0) {
                    Write-Host 'Sync dependency installation failed.'
                    return
                }
            }

            Write-Host 'Running one read-only sync dry run. No Firestore or app data will be changed.'
            node server\clinch-sync.mjs
            if ($LASTEXITCODE -eq 0) {
                Write-Host 'Dry run completed without blockers. Review all proposed changes above.'
                $syncApproval = Read-Host 'Type LIVE to start continuous sync to Firestore; press Enter to leave sync stopped'
                if ($syncApproval -ceq 'LIVE') {
                    $env:CLINCH_SYNC_LIVE = '1'
                    Write-Host 'Starting live sync. Press Ctrl+C to stop.'
                    node server\clinch-sync.mjs
                }
                else {
                    Write-Host 'Live sync was not started. This window can be closed after review.'
                }
            }
            else {
                Write-Host 'Dry run found a blocker. Live sync was not started; review the error above.'
            }
        }
        'Owner' {
            $host.UI.RawUI.WindowTitle = 'Clinch Demo - Flutter Owner App'
            Set-Location -LiteralPath $windowsAppDir
            $firebaseApiDefine = '--dart-define=CLINCH_FIREBASE_API_KEY=' + $env:CLINCH_FIREBASE_API_KEY
            flutter run -d windows `
                --dart-define=CLINCH_PRIMARY_AUTH_FIREBASE=true `
                --dart-define=CLINCH_API_URL=http://127.0.0.1:8788 `
                $firebaseApiDefine `
                --dart-define=CLINCH_FIREBASE_FUNCTION_URL=http://127.0.0.1:5001/clinch-demo/asia-southeast1/verifyOwnerAccess `
                --dart-define=CLINCH_RECEIPT_FUNCTION_URL=http://127.0.0.1:5001/clinch-demo/asia-southeast1/extractPurchaseReceipt
        }
    }

    if ($LASTEXITCODE -ne 0) {
        Write-Host "$Worker process exited with code $LASTEXITCODE. This window will remain open."
    }
    return
}

# Validate tools, required configuration, and ports before starting any windows.
foreach ($tool in @('node', 'npm', 'firebase', 'flutter')) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        Write-Error "Required command is unavailable: $tool"
        exit 1
    }
}
if ([string]::IsNullOrWhiteSpace($env:CLINCH_FIREBASE_API_KEY)) {
    Write-Error 'Set CLINCH_FIREBASE_API_KEY in the invoking environment. Its value is never displayed or saved.'
    exit 1
}
if ([string]::IsNullOrWhiteSpace($env:CLINCH_OWNER_EMAIL)) {
    Write-Error 'Set CLINCH_OWNER_EMAIL in the invoking environment before starting the API.'
    exit 1
}
if (Test-Path -LiteralPath $pidFile) {
    Write-Error 'A launcher PID file already exists. Run this script with -Stop before starting another demo.'
    exit 1
}
foreach ($port in @(5001, 8788)) {
    $listeners = @(Get-NetTCPConnection -State Listen -LocalPort $port -ErrorAction SilentlyContinue)
    if ($listeners.Count -gt 0) {
        Write-Error "Port $port is busy. Stop the existing service before starting the demo."
        exit 1
    }
}

# Start each process window, save its PID, and wait for listener-based readiness.
$script:trackedProcesses = @()
function Save-ProcessList {
    $state = [pscustomobject]@{ Processes = @($script:trackedProcesses) }
    $state | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $pidFile -Encoding ASCII
}

function Start-WorkerWindow {
    param([string]$Name)

    $arguments = '-NoExit -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -Worker ' + $Name
    $process = Start-Process -FilePath 'powershell.exe' `
        -ArgumentList $arguments `
        -WorkingDirectory $PSScriptRoot `
        -PassThru
    $script:trackedProcesses += [pscustomobject]@{
        Id = $process.Id
        StartTime = $process.StartTime.ToUniversalTime().ToString('o')
        Name = $Name
    }
    Save-ProcessList
    return $process
}

function Wait-ForPort {
    param([int]$Port)

    $deadline = (Get-Date).AddSeconds(60)
    while ((Get-Date) -lt $deadline) {
        $listeners = @(Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue)
        if ($listeners.Count -gt 0) {
            return $true
        }
        Start-Sleep -Seconds 1
    }
    return $false
}

function Wait-ForOwnerFunction {
    $url = 'http://127.0.0.1:5001/clinch-demo/asia-southeast1/verifyOwnerAccess'
    $deadline = (Get-Date).AddSeconds(60)
    while ((Get-Date) -lt $deadline) {
        try {
            Invoke-WebRequest -Uri $url -Method Get -UseBasicParsing -TimeoutSec 2 -ErrorAction Stop | Out-Null
        }
        catch {
            $response = $_.Exception.Response
            if ($response -and [int]$response.StatusCode -eq 405 -and
                $response.ContentType -match 'application/json') {
                return $true
            }
        }
        Start-Sleep -Seconds 1
    }
    return $false
}

Write-Host 'Starting Firebase Functions emulator...'
$null = Start-WorkerWindow -Name 'Functions'
if (Wait-ForPort -Port 5001) {
    if (Wait-ForOwnerFunction) {
        Write-Host 'SUCCESS: verifyOwnerAccess is loaded and the Functions emulator is ready.'
    }
    else {
        Write-Error 'TIMEOUT: verifyOwnerAccess was not loaded within 60 seconds. Inspect the Functions emulator window.'
        exit 1
    }
}
else {
    Write-Error 'TIMEOUT: Functions emulator did not open port 5001 within 60 seconds. Inspect its window.'
    exit 1
}

Write-Host 'Starting Windows Node API...'
$null = Start-WorkerWindow -Name 'Api'
if (Wait-ForPort -Port 8788) {
    Write-Host 'SUCCESS: Windows Node API is listening on port 8788.'
}
else {
    Write-Error 'TIMEOUT: Windows Node API did not open port 8788 within 60 seconds. Inspect its window.'
    exit 1
}

Write-Host 'Starting website-to-Owner sync runner (dry run first)...'
$null = Start-WorkerWindow -Name 'Sync'
Write-Host 'SUCCESS: Sync runner window opened. Review the dry-run output there; type LIVE in that window only if the changes are expected.'

Write-Host 'Starting Flutter Owner app...'
$null = Start-WorkerWindow -Name 'Owner'
Write-Host 'SUCCESS: Flutter Owner app window opened. Review it for build and runtime status.'
Write-Host "Use .\start-demo.ps1 -Stop to stop only this launcher's processes."
