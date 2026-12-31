param(
    [int]$ParentProcessId,
    [long]$ParentStartTicks,
    [long]$SessionStartTicks,
    [string]$SessionId,
    [string]$ProjectRoot,
    [string]$MySqlService = "MySQL80",
    [ValidateSet("true", "false", "True", "False")]
    [string]$MySqlWasRunning = "true"
)

$ErrorActionPreference = "SilentlyContinue"
$mysqlWasAlreadyRunning = $MySqlWasRunning -ieq "true"

function Test-ParentWindowProcess {
    try {
        $process = Get-Process -Id $ParentProcessId -ErrorAction Stop
        return $process.StartTime.ToUniversalTime().Ticks -eq $ParentStartTicks
    }
    catch { return $false }
}

while (Test-ParentWindowProcess) {
    Start-Sleep -Seconds 1
}

$windowClosedTicks = [DateTime]::UtcNow.Ticks
Start-Sleep -Seconds 2
$logRoot = Join-Path $ProjectRoot ".run-logs"
$logPath = Join-Path $logRoot "shutdown.log"
New-Item -ItemType Directory -Force $logRoot | Out-Null
Add-Content -Path $logPath -Value "[$([DateTime]::Now.ToString('o'))] Window closed; stopping project processes."

$statePath = Join-Path $logRoot "run-state.json"
if (Test-Path $statePath) {
    try {
        $state = Get-Content -Raw -Path $statePath | ConvertFrom-Json
        $stateSessionId = [string]$state.session_id
        if ($SessionId -and $stateSessionId -and $stateSessionId -ne $SessionId) {
            Add-Content -Path $logPath -Value "[$([DateTime]::Now.ToString('o'))] A newer backend session owns the services; leaving them running."
            exit 0
        }
        $stateTicks = [DateTimeOffset]::Parse($state.started_at).UtcDateTime.Ticks
        if ($stateTicks -ge $SessionStartTicks -and $stateTicks -le $windowClosedTicks) {
            $targets = @(
                @{ Pid = $state.backend_pid; Pattern = "uvicorn app\.main:app" },
                @{ Pid = $state.public_site_pid; Pattern = "http\.server.*5500" }
            )
            foreach ($target in $targets) {
                $processId = 0
                if (-not [int]::TryParse([string]$target.Pid, [ref]$processId) -or $processId -le 0) { continue }
                $process = Get-CimInstance Win32_Process -Filter "ProcessId = $processId"
                if (-not $process -or $process.CommandLine -notmatch $target.Pattern) { continue }
                $started = Get-Process -Id $processId -ErrorAction SilentlyContinue
                if (-not $started) { continue }
                $startedTicks = $started.StartTime.ToUniversalTime().Ticks
                if ($startedTicks -lt $SessionStartTicks -or $startedTicks -gt $windowClosedTicks) { continue }
                & "$env:SystemRoot\System32\taskkill.exe" /PID $processId /T /F | Out-Null
                Add-Content -Path $logPath -Value "[$([DateTime]::Now.ToString('o'))] Stopped process tree $processId."
            }
        }
    }
    catch {
        Add-Content -Path $logPath -Value "[$([DateTime]::Now.ToString('o'))] Could not read the run state: $($_.Exception.Message)"
    }
}

if (-not $mysqlWasAlreadyRunning) {
    try {
        $mysql = Get-Service -Name $MySqlService -ErrorAction Stop
        if ($mysql.Status -ne "Stopped") {
            Stop-Service -Name $MySqlService -Force
            $mysql.WaitForStatus("Stopped", [TimeSpan]::FromSeconds(45))
            Add-Content -Path $logPath -Value "[$([DateTime]::Now.ToString('o'))] Stopped MySQL service $MySqlService started by this run."
        }
    }
    catch {
        Add-Content -Path $logPath -Value "[$([DateTime]::Now.ToString('o'))] MySQL stop failed: $($_.Exception.Message)"
    }
}
else {
    Add-Content -Path $logPath -Value "[$([DateTime]::Now.ToString('o'))] MySQL was already running; leaving it untouched."
}
