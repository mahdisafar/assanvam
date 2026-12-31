# راهنمای استقرار فعلی

این راهنما وضعیت نسخهٔ نمایشی آنلاین را ثبت می‌کند. نسخهٔ محلی Windows همچنان با `run-system.bat` اجرا می‌شود.

## نشانی و اجزای فعال

- سایت: `https://ieproject.ir` و `https://www.ieproject.ir`
- ورود و پرتال: `/login.html` و `/portal.html`
- مستند API: `/docs`
- سلامت API: `/api/health`؛ پاسخ سالم `{"status":"ok"}` است.
- نسخهٔ ویندوز کارکنان x64: `https://ieproject.ir/downloads/AssanVam-Staff-Setup-1.0.3.exe`؛ حجم `29,436,431` بایت.
- دامنه‌های اصلی و `www` به IP عمومی سرور `79.127.54.80` می‌رسند. درخواست HTTP به HTTPS منتقل می‌شود.
- سیستم‌عامل سرور CentOS Stream 9 است. Nginx وب و HTTPS را ارائه می‌کند، `ieproject-api.service` برنامهٔ FastAPI را اجرا می‌کند و MariaDB 10.5.29 پایگاه داده است.
- فایل برنامه در `/opt/ieproject` است. Uvicorn روی `127.0.0.1:8000` گوش می‌دهد؛ MariaDB هم فقط روی loopback استفاده می‌شود. برای کار عادی، درگاه پایگاه داده را عمومی نکنید.
- تنظیمات محرمانه در `/opt/ieproject/.env` هستند و عمداً در این راهنما نوشته نشده‌اند.

## وضعیت و بررسی سرویس‌ها

با SSH و دسترسی مدیر سرور:

```bash
systemctl is-active nginx mariadb ieproject-api
systemctl status ieproject-api --no-pager
journalctl -u ieproject-api -n 100 --no-pager
curl -fsS https://ieproject.ir/api/health
```

وضعیت نسخهٔ دیتابیس برنامه:

```bash
cd /opt/ieproject/backend
../venv/bin/alembic current
```

در بررسی ۲۰۲۶-۱۲-۲۱، هر سه سرویس فعال بودند و Alembic روی `0002_integrity_and_queue_indexes` قرار داشت. برای انتشار تغییر کد، پیش از `alembic upgrade head` بکاپ بگیرید و سرویس را پس از استقرار دوباره بررسی کنید. فرمان seed را بی‌دلیل روی دادهٔ جاری اجرا نکنید؛ دادهٔ نمونهٔ موجود برای نمایش استفاده می‌شود.

## بکاپ MariaDB

در بررسی ۲۰۲۶-۱۲-۲۱، بکاپ فشردهٔ دیتابیس در مسیر زیر ساخته شد:

`/var/backups/ieproject/student_loan_fund_20261221_105915.sql.gz`

دسترسی فایل `600` و پوشهٔ بکاپ `700` است. دستور زیر یک بکاپ تازه می‌سازد و کامل‌بودن آرشیو را بررسی می‌کند:

```bash
set -o pipefail
umask 077
mkdir -p /var/backups/ieproject
stamp=$(date -u +%Y%m%d_%H%M%S)
backup="/var/backups/ieproject/student_loan_fund_${stamp}.sql.gz"
mariadb-dump --single-transaction --quick --skip-lock-tables --routines --triggers --hex-blob student_loan_fund | gzip -9 > "$backup"
chmod 600 "$backup"
gzip -t "$backup"
sha256sum "$backup"
```

بازیابی آزمایشی را فقط در دیتابیس موقت انجام دهید تا نسخهٔ جاری تغییر نکند:

```bash
restore_db="ie_restore_verify_$(date -u +%Y%m%d_%H%M%S)"
mariadb -e "CREATE DATABASE ${restore_db} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
gzip -dc /var/backups/ieproject/student_loan_fund_20261221_105915.sql.gz | mariadb "$restore_db"
mariadb "$restore_db" -e 'SHOW TABLES'
# پس از مقایسهٔ شمار جدول‌ها با دیتابیس اصلی، دیتابیس موقت آزمون را حذف کنید
mariadb -e "DROP DATABASE ${restore_db}"
```

این بکاپ روی همان VPS نگهداری می‌شود. نسخهٔ خارج از سرور یا زمان‌بندی خودکار بکاپ در این دور تنظیم نشده است. برای رخداد واقعی، قبل از بازیابی روی دیتابیس اصلی توقف سرویس و برنامهٔ بازگشت جداگانه لازم است؛ فرمان بازیابی بالا عمداً به دیتابیس آزمایشی محدود است.

## HTTPS و DNS

گواهی Let’s Encrypt برای دامنه و `www` نصب شده و تمدید خودکار Certbot فعال است. در بررسی آنلاین، هر دو صفحه با HTTPS پاسخ `200` دادند و HTTP آن‌ها به HTTPS با `301` رفت. پس از تغییر DNS یا وب‌سرور، ابتدا `curl -I https://ieproject.ir` و سپس `/api/health` را بررسی کنید.

## انتشار نسخهٔ ویندوز کارکنان

Setup نسخهٔ `1.0.3` از بیلد Release ویندوز با `STAFF_ONLY=true` و نشانی `https://ieproject.ir/api` ساخته شد. برای دریافت به صفحهٔ اصلی مراجعه کنید یا مستقیم از لینک بالا استفاده کنید. فایل در `/var/www/ieproject/downloads/AssanVam-Staff-Setup-1.0.3.exe` و با مجوز `644` قرار دارد.

SHA-256 فایل منتشرشده:

`e743b9361a84724c2f122aa1b5ac9b5ff1bfeb41143777bbe97f91b078a334ec`

هدرهای HTTPS با `HEAD` بررسی شدند و دریافت کامل فایل از دامنه با SHA-256 بیلد محلی برابر بود. این برنامه برای کارکنان است؛ API همچنان ورود و مجوزهای نقش را روی سرور بررسی می‌کند.
