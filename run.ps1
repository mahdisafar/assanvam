[CmdletBinding()]
param(
    [string]$MySqlService = "MySQL80",
    [switch]$SkipSeed,
    [switch]$BackendOnly
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $PSCommandPath
$BackendRoot = Join-Path $ProjectRoot "backend"
$FrontendRoot = Join-Path $ProjectRoot "frontend"
$BackendPython = Join-Path $BackendRoot ".venv\Scripts\python.exe"

function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object System.Security.Principal.WindowsPrincipal -ArgumentList $identity
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

$mysqlServiceState = Get-Service -Name $MySqlService -ErrorAction Stop
if ($mysqlServiceState.Status -ne "Running" -and -not (Test-IsAdministrator)) {
    Write-Host "برای روشن‌کردن سرویس MySQL، پنجرهٔ تأیید مدیر ویندوز را بپذیرید." -ForegroundColor Yellow
    $hostExe = (Get-Process -Id $PID).Path
    $arguments = @(
        "-NoExit",
        "-NoProfile",
        "-ExecutionPolicy",
        "Bypass",
        "-File",
        "`"$PSCommandPath`"",
        "-MySqlService",
        $MySqlService
    )
    if ($SkipSeed) { $arguments += "-SkipSeed" }
    try {
        Start-Process -FilePath $hostExe -ArgumentList $arguments -Verb RunAs
        exit 0
    }
    catch {
        Write-Error "اجرای مدیر ویندوز پذیرفته نشد: $($_.Exception.Message)"
        exit 1
    }
}

Set-Location $ProjectRoot
if (-not (Test-Path (Join-Path $ProjectRoot ".env"))) {
    throw "فایل .env پیدا نشد. ابتدا تنظیمات اتصال دیتابیس را در .env وارد کنید."
}
if (-not (Test-Path $BackendPython)) {
    $python = Get-Command python -ErrorAction Stop
    & $python.Source -m venv (Join-Path $BackendRoot ".venv")
    if ($LASTEXITCODE -ne 0) { throw "ساخت محیط Python بک‌اند ناموفق بود." }
    $BackendPython = Join-Path $BackendRoot ".venv\Scripts\python.exe"
    & $BackendPython -m pip install -r (Join-Path $BackendRoot "requirements.txt")
    if ($LASTEXITCODE -ne 0) { throw "نصب وابستگی‌های بک‌اند ناموفق بود." }
}
$runLogRoot = Join-Path $ProjectRoot ".run-logs"
New-Item -ItemType Directory -Force $runLogRoot | Out-Null

function Save-RunState([int]$BackendPid, [int]$FrontendPid, [int]$PublicSitePid) {
    $previous = $null
    $statePath = Join-Path $runLogRoot "run-state.json"
    if (Test-Path $statePath) {
        try { $previous = Get-Content -Raw $statePath | ConvertFrom-Json } catch {}
    }
    $sessionId = $env:INTERNET_ENGINEERING_RUN_SESSION_ID
    if (-not $sessionId -and $previous) { $sessionId = [string]$previous.session_id }
    $wasRunning = $null
    if ($previous -and $null -ne $previous.mysql_was_running) { $wasRunning = [bool]$previous.mysql_was_running }
    $startedAt = (Get-Date).ToString("o")
    if ($previous -and $previous.started_at) { $startedAt = [string]$previous.started_at }
    $state = [ordered]@{
        mysql_service = $MySqlService
        mysql_was_running = $wasRunning
        backend_pid = if ($BackendPid -gt 0) { $BackendPid } else { $null }
        frontend_pid = if ($FrontendPid -gt 0) { $FrontendPid } else { $null }
        public_site_pid = if ($PublicSitePid -gt 0) { $PublicSitePid } else { $null }
        started_at = $startedAt
        session_id = $sessionId
    }
    $temporaryPath = "$statePath.tmp"
    [System.IO.File]::WriteAllText($temporaryPath, ($state | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $temporaryPath -Destination $statePath -Force
}

function Test-TcpPort([int]$Port) {
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $pending = $client.BeginConnect("127.0.0.1", $Port, $null, $null)
        if (-not $pending.AsyncWaitHandle.WaitOne(500)) { return $false }
        $client.EndConnect($pending)
        return $true
    }
    catch { return $false }
    finally { $client.Close() }
}

if (Test-TcpPort 5500) {
    $publicIndex = $null
    try { $publicIndex = Invoke-WebRequest "http://127.0.0.1:5500/index.html" -TimeoutSec 3 -UseBasicParsing }
    catch { throw "درگاه 5500 از قبل توسط برنامه‌ای اشغال شده که سایت آسان‌وام نیست." }
    if ($publicIndex.Content -notmatch "صندوق قرض دانشجویی") {
        throw "درگاه 5500 از قبل توسط برنامه‌ای اشغال شده که سایت آسان‌وام نیست."
    }
}

function Wait-TcpPort([int]$Port, [int]$TimeoutSeconds, $Process, [string]$ErrorLog) {
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        if ($Process) {
            $Process.Refresh()
            if ($Process.HasExited) {
                if (Test-Path $ErrorLog) { Get-Content $ErrorLog -Tail 25 | Write-Host }
                throw "فرایند اجرا پیش از آماده‌شدن درگاه $Port متوقف شد."
            }
        }
        if (Test-TcpPort $Port) { return }
        Start-Sleep -Seconds 1
    }
    if ($Process -and (Test-Path $ErrorLog)) { Get-Content $ErrorLog -Tail 25 | Write-Host }
    throw "درگاه $Port پس از $TimeoutSeconds ثانیه آماده نشد."
}

function Stop-ProjectBackendOnPort {
    $listeners = @(Get-NetTCPConnection -LocalPort 8000 -State Listen -ErrorAction SilentlyContinue)
    if (-not $listeners) { return }

    $processById = @{}
    foreach ($process in Get-CimInstance Win32_Process) {
        $processById[[int]$process.ProcessId] = $process
    }

    $rootIds = @()
    foreach ($listener in $listeners) {
        $currentId = [int]$listener.OwningProcess
        $root = $null
        for ($depth = 0; $depth -lt 16 -and $currentId -gt 0; $depth++) {
            $process = $processById[$currentId]
            if (-not $process) { break }
            $isProjectPython = [string]::Equals(
                [string]$process.ExecutablePath,
                $BackendPython,
                [StringComparison]::OrdinalIgnoreCase
            )
            if ($isProjectPython) {
                $root = $process
                break
            }
            $parentId = 0
            if (-not [int]::TryParse([string]$process.ParentProcessId, [ref]$parentId)) { break }
            $currentId = $parentId
        }
        if (-not $root) {
            throw "پردازش مالک درگاه 8000 متعلق به اجرای قابل‌شناسایی این پروژه نیست؛ برای جلوگیری از بستن برنامهٔ دیگری، API متوقف نشد."
        }
        $rootIds += [int]$root.ProcessId
    }

    foreach ($rootId in ($rootIds | Sort-Object -Unique)) {
        & "$env:SystemRoot\System32\taskkill.exe" /PID $rootId /T /F | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "توقف نسخهٔ قبلی API ناموفق بود." }
    }

    $deadline = (Get-Date).AddSeconds(30)
    while ((Test-TcpPort 8000) -and (Get-Date) -lt $deadline) { Start-Sleep -Seconds 1 }
    if (Test-TcpPort 8000) { throw "درگاه 8000 پس از توقف API قبلی آزاد نشد." }
}

Write-Host "روشن‌کردن MySQL ($MySqlService)..." -ForegroundColor Cyan
$mysql = Get-Service -Name $MySqlService -ErrorAction Stop
if ($mysql.Status -ne "Running") { Start-Service -Name $MySqlService }
$mysql.WaitForStatus("Running", [TimeSpan]::FromSeconds(60))
Wait-TcpPort -Port 3306 -TimeoutSeconds 60 -Process $null -ErrorLog ""

$dbBootstrap = @'
import re, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))
from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url
from app.core.config import settings
url = make_url(settings.DATABASE_URL)
name = url.database or ""
if not re.fullmatch(r"[A-Za-z0-9_]+", name):
    print("نام دیتابیس در DATABASE_URL معتبر نیست.", file=sys.stderr)
    raise SystemExit(2)
engine = create_engine(url.set(database=None), connect_args={"connect_timeout": 10})
try:
    with engine.begin() as connection:
        connection.execute(text(f"CREATE DATABASE IF NOT EXISTS `{name}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"))
    print("پایگاه داده آماده است.")
except Exception as exc:
    original = getattr(exc, "orig", None)
    code = original.args[0] if original is not None and getattr(original, "args", None) else type(exc).__name__
    print(f"ساخت/بررسی دیتابیس ناموفق بود (خطای {code}). دسترسی کاربر DATABASE_URL را بررسی کنید.", file=sys.stderr)
    raise SystemExit(10 if code in (1044, 1045, 1049) else 1)
finally:
    engine.dispose()
'@

$rootBootstrap = @'
import os, re, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))
from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url
from app.core.config import settings
root_password = os.environ.pop("INTERNET_ENGINEERING_MYSQL_ROOT_PASSWORD", "")
url = make_url(settings.DATABASE_URL)
name, user, host, app_password = url.database or "", url.username or "", url.host or "", url.password
if not re.fullmatch(r"[A-Za-z0-9_]+", name) or not re.fullmatch(r"[A-Za-z0-9_]+", user) or not re.fullmatch(r"[A-Za-z0-9_.%\-]+", host) or app_password is None:
    print("تنظیمات DATABASE_URL برای ساخت کاربر معتبر نیست.", file=sys.stderr)
    raise SystemExit(2)
if not root_password:
    print("رمز root وارد نشده است.", file=sys.stderr)
    raise SystemExit(2)
# SQLAlchemy URL.set(database=None) preserves the existing database; connect to
# MySQL's built-in schema so root can create the configured application database.
root_url = url.set(username="root", password=root_password, database="mysql")
engine = create_engine(root_url, connect_args={"connect_timeout": 10})
account = f"`{user}`@`{host}`"
try:
    with engine.begin() as connection:
        connection.execute(text(f"CREATE DATABASE IF NOT EXISTS `{name}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"))
        connection.exec_driver_sql(f"CREATE USER IF NOT EXISTS {account} IDENTIFIED BY %s", (app_password,))
        connection.exec_driver_sql(f"ALTER USER {account} IDENTIFIED BY %s", (app_password,))
        connection.exec_driver_sql(f"GRANT ALL PRIVILEGES ON `{name}`.* TO {account}")
    print("دیتابیس و کاربر اپ آماده شدند؛ رمز مدیر ذخیره نشد.")
except Exception as exc:
    original = getattr(exc, "orig", None)
    code = original.args[0] if original is not None and getattr(original, "args", None) else type(exc).__name__
    print(f"آماده‌سازی با حساب root ناموفق بود (خطای {code}).", file=sys.stderr)
    raise SystemExit(1)
finally:
    engine.dispose()
tested = create_engine(url, connect_args={"connect_timeout": 10})
try:
    with tested.connect() as connection:
        connection.execute(text("SELECT 1"))
except Exception as exc:
    original = getattr(exc, "orig", None)
    code = original.args[0] if original is not None and getattr(original, "args", None) else type(exc).__name__
    print(f"اتصال کاربر اپ پس از آماده‌سازی ناموفق بود (خطای {code}).", file=sys.stderr)
    raise SystemExit(1)
finally:
    tested.dispose()
'@

$dbBootstrapPath = Join-Path $runLogRoot "mysql-bootstrap.py"
$rootBootstrapPath = Join-Path $runLogRoot "mysql-root-bootstrap.py"
[System.IO.File]::WriteAllText($dbBootstrapPath, $dbBootstrap, (New-Object System.Text.UTF8Encoding($false)))
[System.IO.File]::WriteAllText($rootBootstrapPath, $rootBootstrap, (New-Object System.Text.UTF8Encoding($false)))

Push-Location $BackendRoot
try {
    & $BackendPython $dbBootstrapPath
    if ($LASTEXITCODE -eq 10) {
        Write-Host "حساب اپ به MySQL دسترسی ندارد. برای ساخت دیتابیس و اعطای دسترسی محدود به همین دیتابیس، رمز root را وارد کنید؛ رمز نمایش داده یا ذخیره نمی‌شود." -ForegroundColor Yellow
        $secureRootPassword = Read-Host "رمز root MySQL" -AsSecureString
        $rootBstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureRootPassword)
        $rootPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($rootBstr)
        try {
            $env:INTERNET_ENGINEERING_MYSQL_ROOT_PASSWORD = $rootPassword
            & $BackendPython $rootBootstrapPath
            $rootSetupExitCode = $LASTEXITCODE
        }
        finally {
            Remove-Item Env:\INTERNET_ENGINEERING_MYSQL_ROOT_PASSWORD -ErrorAction SilentlyContinue
            $rootPassword = $null
            [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($rootBstr)
        }
        if ($rootSetupExitCode -ne 0) { throw "آماده‌سازی دیتابیس با root ناموفق بود؛ اطلاعات مدیر MySQL را بررسی کنید." }
    }
    elseif ($LASTEXITCODE -ne 0) { throw "دیتابیس آماده نشد؛ تنظیمات MySQL و DATABASE_URL را بررسی کنید." }
    & $BackendPython -m alembic upgrade head
    if ($LASTEXITCODE -ne 0) { throw "اجرای مهاجرت‌های Alembic ناموفق بود." }
}
finally {
    Pop-Location
    Remove-Item $dbBootstrapPath,$rootBootstrapPath -Force -ErrorAction SilentlyContinue
}

if (-not $SkipSeed) {
    & $BackendPython (Join-Path $ProjectRoot "database\seed.py")
    if ($LASTEXITCODE -ne 0) { throw "ثبت داده‌های نمونه ناموفق بود." }
}

$backendAlreadyRunning = Test-TcpPort 8000
if ($backendAlreadyRunning) {
    try {
        $existingHealth = Invoke-RestMethod "http://127.0.0.1:8000/api/health" -TimeoutSec 3
        if ($existingHealth.status -ne "ok") { throw "Unexpected health response." }
    }
    catch { throw "درگاه 8000 اشغال است، اما API این پروژه پاسخ نمی‌دهد." }
    if ($BackendOnly -and $env:CORS_ALLOW_ALL_ORIGINS -eq "true") {
        Write-Host "API قبلی روی درگاه 8000 با حالت موقت CORS دوباره راه‌اندازی می‌شود." -ForegroundColor Yellow
        Stop-ProjectBackendOnPort
        $backendAlreadyRunning = $false
    }
}

if ($backendAlreadyRunning) {
    Write-Host "بک‌اند از قبل روی درگاه 8000 فعال است."
    $backendProcess = $null
}
else {
    $backendProcess = Start-Process -FilePath $BackendPython `
        -ArgumentList @("-m", "uvicorn", "app.main:app", "--reload", "--host", "127.0.0.1", "--port", "8000") `
        -WorkingDirectory $BackendRoot -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput (Join-Path $runLogRoot "backend.stdout.log") `
        -RedirectStandardError (Join-Path $runLogRoot "backend.stderr.log")
    Save-RunState -BackendPid $backendProcess.Id -FrontendPid 0 -PublicSitePid 0
    Wait-TcpPort -Port 8000 -TimeoutSeconds 45 -Process $backendProcess -ErrorLog (Join-Path $runLogRoot "backend.stderr.log")
    Invoke-RestMethod "http://127.0.0.1:8000/api/health" -TimeoutSec 5 | Out-Null
    Write-Host "بک‌اند آماده است: http://127.0.0.1:8000"
}

if ($BackendOnly) {
    $backendPid = if ($backendProcess) { $backendProcess.Id } else { $null }
    $backendPidForState = if ($backendPid) { $backendPid } else { 0 }
    Save-RunState -BackendPid $backendPidForState -FrontendPid 0 -PublicSitePid 0
    Write-Host "`nMySQL و API آماده‌اند:" -ForegroundColor Green
    Write-Host "  سلامت API: http://127.0.0.1:8000/api/health"
    Write-Host "  مستند API: http://127.0.0.1:8000/docs"
    return
}

$publicAlreadyRunning = Test-TcpPort 5500
if ($publicAlreadyRunning) {
    Write-Host "درگاه سایت عمومی 5500 از قبل فعال است."
    $publicProcess = $null
}
else {
    $publicProcess = Start-Process -FilePath $BackendPython `
        -ArgumentList @("-m", "http.server", "5500", "--bind", "127.0.0.1", "--directory", (Join-Path $ProjectRoot "public")) `
        -WorkingDirectory $ProjectRoot -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput (Join-Path $runLogRoot "public.stdout.log") `
        -RedirectStandardError (Join-Path $runLogRoot "public.stderr.log")
    $backendPidForState = if ($backendProcess) { $backendProcess.Id } else { 0 }
    Save-RunState -BackendPid $backendPidForState -FrontendPid 0 -PublicSitePid $publicProcess.Id
    Wait-TcpPort -Port 5500 -TimeoutSeconds 20 -Process $publicProcess -ErrorLog (Join-Path $runLogRoot "public.stderr.log")
    Write-Host "صفحات عمومی آماده‌اند: http://127.0.0.1:5500"
}

$backendPid = if ($backendProcess) { $backendProcess.Id } else { $null }
$frontendPid = if ($frontendProcess) { $frontendProcess.Id } else { $null }
$publicPid = if ($publicProcess) { $publicProcess.Id } else { $null }
$backendPidForState = if ($backendPid) { $backendPid } else { 0 }
$frontendPidForState = if ($frontendPid) { $frontendPid } else { 0 }
$publicPidForState = if ($publicPid) { $publicPid } else { 0 }
Save-RunState -BackendPid $backendPidForState -FrontendPid $frontendPidForState -PublicSitePid $publicPidForState

Write-Host "`nهمه سرویس‌ها آماده‌اند:" -ForegroundColor Green
Write-Host "  سایت HTML/CSS: http://127.0.0.1:5500"
Write-Host "  پنل متقاضی:    http://127.0.0.1:5500/login.html"
Write-Host "  پنل مدیریت:    http://127.0.0.1:5500/portal.html"
Write-Host "  مستند API:    http://127.0.0.1:8000/docs"
Write-Host "  سلامت API:    http://127.0.0.1:8000/api/health"
Write-Host "گزارش اجراها در پوشه .run-logs ذخیره می‌شود."
Start-Process "http://127.0.0.1:5500"
