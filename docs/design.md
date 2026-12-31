# طراحی آسان‌وام

## نقشه صفحات

```text
صفحه عمومی خانه ─┬─ راهنمای وام
                 ├─ درباره صندوق
                 ├─ ورود / ثبت‌نام
                 └─ بازیابی مسیر با راهنمای پشتیبانی (در این نسخه دستی)
متقاضی ──────────┬─ داشبورد و پرونده‌های من
                 ├─ فرم ثبت / اصلاح
                 └─ جزئیات، تاریخچه و اقساط
کارکنان ─────────┬─ صف مشترک کارشناس و مدیر
                 ├─ جزئیات پرونده و اقدامات نقش‌محور
                 └─ داشبورد آماری گزارش‌گر
```

## وایرفریم‌های کلیدی

### فرم درخواست

```text
┌──────────────────── آسان‌وام | فرم درخواست ────────────────────┐
│ گام ۱ از ۳: هدف، مبلغ و مدت                                    │
│ هدف [شهریه ▼]   مبلغ [____________ تومان]   مدت [۱۲ ماه ▼]     │
│ سقف شخصی از API [________]       برآورد قسط [________]          │
│ گام ۲: نام و کد ملی ضامن اول                                    │
│ گام ۳: نام و کد ملی ضامن دوم                                    │
│ [بازبینی اطلاعات] [ثبت نهایی]                                   │
└──────────────────────────────────────────────────────────────────┘
```

### جزئیات متقاضی

```text
┌──────────────────── پرونده AV-{id} ────────────────────────────┐
│ مبلغ | هدف | مدت | آخرین وضعیت | اقدام بعدی                    │
│ ثبت ━ بررسی ━ تصمیم ━ پرداخت ━ اقساط                            │
│ یادداشت کارشناس / علت رد                                        │
│ تاریخچه: وضعیت قبلی → جدید | عامل | زمان | توضیح                │
│ جدول اقساط، فقط پس از پرداخت                                    │
│ [اصلاح و ارسال مجدد، فقط NEEDS_FIX]                             │
└──────────────────────────────────────────────────────────────────┘
```

### صف کارکنان

```text
┌────────────── صف درخواست‌ها ──────────────────────────────────┐
│ جست‌وجوی کد [____] وضعیت [همه ▼] [پاک‌کردن]                   │
│ کد | متقاضی | مبلغ | وضعیت | تاریخ | [جزئیات]                  │
│ جزئیات: ضامنان | تاریخچه | یادداشت | اقدام مجاز برای نقش        │
│ [شروع] [اصلاح] [رد] [تأیید کارشناسی] [تأیید مدیر] [پرداخت]    │
└──────────────────────────────────────────────────────────────────┘
```

## گردش وضعیت

```mermaid
stateDiagram-v2
  [*] --> SUBMITTED: applicant submits
  SUBMITTED --> UNDER_REVIEW: officer starts
  SUBMITTED --> AUTO_ESCALATED: system after 72h
  AUTO_ESCALATED --> UNDER_REVIEW: officer starts
  UNDER_REVIEW --> NEEDS_FIX: officer with note
  NEEDS_FIX --> SUBMITTED: owner resubmits
  UNDER_REVIEW --> REJECTED: officer with note
  UNDER_REVIEW --> APPROVED: officer approves <= 10m
  UNDER_REVIEW --> OFFICER_APPROVED: officer approves > 10m
  OFFICER_APPROVED --> APPROVED: manager approves
  OFFICER_APPROVED --> REJECTED: manager rejects with note
  APPROVED --> PAID: manager records demo payment
```

## معماری

```mermaid
flowchart LR
  Browser[HTML CSS JavaScript] -->|HTTP localhost| API[FastAPI]
  API -->|SQLAlchemy| DB[(MySQL)]
  Flutter[Flutter app, existing optional client] -->|same API| API
```

مرورگر و Flutter تنها با API حرف می‌زنند. MySQL پورت عمومی یا اتصال مستقیم مرورگر ندارد. پنل وب برای دفاع مسیر کامل را انجام می‌دهد.

## ERD

```mermaid
erDiagram
  USERS ||--o{ LOAN_REQUESTS : owns
  LOAN_REQUESTS ||--o{ GUARANTORS : has
  LOAN_REQUESTS ||--o{ INSTALLMENTS : repays
  LOAN_REQUESTS ||--o{ STATUS_HISTORY : records
  USERS o|--o{ STATUS_HISTORY : changes
  USERS { int id PK string email UK string role int credit_score }
  LOAN_REQUESTS { int id PK int applicant_id FK bigint amount int months_count string status }
  GUARANTORS { int id PK int loan_request_id FK string national_code }
  INSTALLMENTS { int id PK int loan_request_id FK bigint amount date due_date boolean is_paid }
  STATUS_HISTORY { int id PK int loan_request_id FK int changed_by FK string old_status string new_status datetime created_at }
```

## قواعد طراحی

- واحد مبلغ ورودی و نمایش تومان است و کلاینت اعتبار را مرجع تصمیم نمی‌داند.
- متقاضی فقط پرونده‌های خودش را می‌خواند.
- گزارش‌گر برای ارزیابی، summary فقط خواندنی دریافت می‌کند.
- تصمیم، یادداشت و رویداد تاریخچه در بک‌اند اعتبارسنجی می‌شوند.
- پرداخت آزمایشی و ساخت اقساط در یک تراکنش انجام می‌شود.
- همه صفحات فارسی، RTL، دارای برچسب فرم و قابل استفاده با صفحه‌کلید هستند.
