param(
    [string]$MySqlService = "MySQL80",
    [switch]$BackendOnly,
    [switch]$AllowAllCors
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSCommandPath
$cleanupScript = Join-Path $ProjectRoot "stop-system-on-close.ps1"
$runnerScript = Join-Path $ProjectRoot "run.ps1"
$runLogRoot = Join-Path $ProjectRoot ".run-logs"
New-Item -ItemType Directory -Force $runLogRoot | Out-Null

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object System.Security.Principal.WindowsPrincipal -ArgumentList $identity
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "Run this file through run-system.bat so MySQL can be stopped when the window closes."
}

$sessionId = [Guid]::NewGuid().ToString("N")
if ($BackendOnly -and $AllowAllCors) {
    $listeners = @(Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue)
    if ($listeners) {
        $apiHealth = $null
        try { $apiHealth = Invoke-RestMethod "http://127.0.0.1:8000/api/health" -TimeoutSec 3 } catch {}
        if ($apiHealth.status -eq "ok") {
            $processById = @{}
            foreach ($process in Get-CimInstance Win32_Process) {
                $processById[[int]$process.ProcessId] = $process
            }
            $priorMysqlWasRunning = $null
            $priorStatePath = Join-Path $runLogRoot "run-state.json"
            if (Test-Path $priorStatePath) {
                try {
                    $priorState = Get-Content -Raw $priorStatePath | ConvertFrom-Json
                    if ($null -ne $priorState.mysql_was_running) { $priorMysqlWasRunning = [bool]$priorState.mysql_was_running }
                }
                catch { throw "وضعیت اجرای قبلی خوانده نشد؛ برای جلوگیری از توقف سرویس اشتباه، پنجرهٔ قبلی را دستی ببندید." }
            }
            $oldWindows = @()
            foreach ($listener in $listeners) {
                $currentId = [int]$listener.OwningProcess
                $oldRunWindowId = 0
                for ($depth = 0; $depth -lt 16 -and $currentId -gt 0; $depth++) {
                    $process = $processById[$currentId]
                    if (-not $process) { break }
                    $isPowerShell = $process.Name -match "^(powershell|pwsh)\.exe$"
                    $runsThisBackendScript = $process.CommandLine -and $process.CommandLine.IndexOf($runnerScript, [StringComparison]::OrdinalIgnoreCase) -ge 0
                    $isBackendOnlyWindow = $process.CommandLine -match "(?i)(?:^|\s)-BackendOnly(?:\s|$)"
                    if ($currentId -ne $PID -and $isPowerShell -and $runsThisBackendScript -and $isBackendOnlyWindow) {
                        $oldRunWindowId = $currentId
                        break
                    }
                    $parentId = 0
                    if (-not [int]::TryParse([string]$process.ParentProcessId, [ref]$parentId)) { break }
                    $currentId = $parentId
                }
                if ($oldRunWindowId -le 0) {
                    throw "درگاه 8000 پاسخ سلامت می‌دهد اما به پنجرهٔ اجرای قبلی run-backend.bat تعلق ندارد. هیچ پردازشی بسته نشد؛ درگاه را دستی بررسی کنید."
                }
                $oldWindows += $oldRunWindowId
            }
            foreach ($oldWindowId in ($oldWindows | Sort-Object -Unique)) {
                Write-Host "Closing the previous run-backend window before applying temporary CORS mode..." -ForegroundColor Yellow
                Stop-Process -Id $oldWindowId -Force -ErrorAction Stop
            }
            if ($oldWindows) {
                $deadline = (Get-Date).AddSeconds(60)
                do {
                    Start-Sleep -Seconds 1
                    $apiStillListening = @(Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue).Count -gt 0
                    $mysqlStillOwnedByOldRun = $false
                    if ($priorMysqlWasRunning -eq $false) {
                        $mysqlState = Get-Service -Name $MySqlService -ErrorAction SilentlyContinue
                        $mysqlStillOwnedByOldRun = $mysqlState -and $mysqlState.Status -ne "Stopped"
                    }
                } while (($apiStillListening -or $mysqlStillOwnedByOldRun) -and (Get-Date) -lt $deadline)
                if ($apiStillListening -or $mysqlStillOwnedByOldRun) {
                    throw "اجرای قبلی پس از ۶۰ ثانیه متوقف نشد؛ اجرای جدید شروع نشد."
                }
            }
        }
    }
}

$mysqlWasRunning = (Get-Service -Name $MySqlService -ErrorAction Stop).Status -eq "Running"
$sessionStartTicks = [DateTime]::UtcNow.Ticks
$initialState = [ordered]@{
    mysql_service = $MySqlService
    mysql_was_running = $mysqlWasRunning
    backend_pid = $null
    frontend_pid = $null
    public_site_pid = $null
    started_at = [DateTime]::UtcNow.ToString("o")
    session_id = $sessionId
}
$initialState | ConvertTo-Json | Set-Content -Encoding utf8 (Join-Path $runLogRoot "run-state.json")

$parentProcess = Get-Process -Id $PID
$parentStartTicks = $parentProcess.StartTime.ToUniversalTime().Ticks
$powershellExe = $parentProcess.Path
$watcherArguments = @(
    "-NoProfile",
    "-ExecutionPolicy",
    "Bypass",
    "-File",
    "`"$cleanupScript`"",
    "-ParentProcessId",
    "$PID",
    "-ParentStartTicks",
    "$parentStartTicks",
    "-SessionStartTicks",
    "$sessionStartTicks",
    "-SessionId",
    "$sessionId",
    "-ProjectRoot",
    "`"$ProjectRoot`"",
    "-MySqlService",
    "`"$MySqlService`"",
    "-MySqlWasRunning",
    ([string]$mysqlWasRunning)
)
$watcher = Start-Process -FilePath $powershellExe -ArgumentList $watcherArguments -WindowStyle Hidden -PassThru
Start-Sleep -Milliseconds 500
$watcher.Refresh()
if ($watcher.HasExited) {
    throw "The shutdown monitor could not start; services were not launched."
}

if ($BackendOnly) {
    Write-Host "Starting MySQL and the API..." -ForegroundColor Cyan
    Write-Host "When this window closes, processes started by this run and MySQL started by this run will stop." -ForegroundColor Yellow
}
else {
    Write-Host "Starting the project stack..." -ForegroundColor Cyan
    Write-Host "When this window closes, the API, public server, and MySQL service started by this run will stop." -ForegroundColor Yellow
}
Write-Host "If MySQL asks for its root password, enter it only at the hidden local prompt."

if ($AllowAllCors) {
    $env:CORS_ALLOW_ALL_ORIGINS = "true"
    $env:INTERNET_ENGINEERING_RUN_SESSION_ID = $sessionId
    Write-Host "Temporary CORS mode: this local API run accepts requests from any origin." -ForegroundColor Yellow
}
else {
    Remove-Item Env:\CORS_ALLOW_ALL_ORIGINS -ErrorAction SilentlyContinue
    $env:INTERNET_ENGINEERING_RUN_SESSION_ID = $sessionId
}

try {
    if ($BackendOnly) {
        & $runnerScript -MySqlService $MySqlService -BackendOnly
    }
    else {
        & $runnerScript -MySqlService $MySqlService
    }
}
catch {
    Write-Host "Startup stopped: $($_.Exception.Message)" -ForegroundColor Red
    if ($BackendOnly) {
        Write-Host "Fix the reported issue, then run run-backend.bat again."
    }
    else {
        Write-Host "Fix the reported issue, then run run-system.bat again."
    }
}

if ($BackendOnly) {
    Write-Host "`nپنجره را باز نگه دار؛ با بستن آن API و MySQL متوقف می‌شوند." -ForegroundColor Green
}
else {
    Write-Host "`nKeep this window open while you use the system. Close it to stop the stack." -ForegroundColor Green
}
