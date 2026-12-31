# مستند API سامانه صندوق قرض دانشجویی

پیش‌فرض آدرس محلی: `http://127.0.0.1:8000`

همه پاسخ‌ها و ورودی‌های JSON هستند، مگر مسیرهای مستندشده. تاریخ‌ها با فرمت ISO 8601 ارسال می‌شوند. مبالغ عدد صحیح به تومان هستند.

## احراز هویت

درخواست‌های محافظت‌شده باید هدر زیر را داشته باشند:

```http
Authorization: Bearer <access_token>
```

نقش کاربر فعال از پایگاه داده و با استفاده از هویت موجود در JWT بررسی می‌شود. کاربر غیرفعال دسترسی ندارد.

## جدول API

| روش | مسیر | نقش مجاز | توضیح |
|---|---|---|---|
| `GET` | `/api/health` | عمومی | بررسی سلامت سرویس |
| `POST` | `/api/auth/register` | عمومی، فقط applicant | ثبت نام درخواست‌کننده |
| `POST` | `/api/auth/login` | عمومی | ورود و دریافت JWT |
| `GET` | `/api/auth/me` | همه نقش‌های فعال | اطلاعات کاربر جاری |
| `POST` | `/api/loans` | applicant | ثبت درخواست با حداقل دو تضمین‌کننده |
| `GET` | `/api/loans/mine` | applicant | فهرست درخواست‌های کاربر جاری |
| `GET` | `/api/loans/{id}` | مالک، officer، manager | جزئیات درخواست؛ گزارش‌گر 403 می‌گیرد |
| `PATCH` | `/api/loans/{id}` | مالک applicant، فقط NEEDS_FIX | ویرایش و ارسال مجدد درخواست |
| `GET` | `/api/officer/loans?status=...&loan_id=...&page=1&page_size=20` | officer، manager | صف مشترک با فیلتر وضعیت، شناسهٔ دقیق و صفحه‌بندی |
| `PATCH` | `/api/loans/{id}/status` | بسته به تغییر وضعیت | تغییر وضعیت و ثبت تاریخچه در یک تراکنش |
| `POST` | `/api/loans/{id}/pay` | manager، فقط APPROVED | پرداخت، ایجاد اقساط و تغییر وضعیت در یک تراکنش |
| `GET` | `/api/loans/{id}/history` | مالک، officer، manager | تاریخچه؛ گزارش‌گر 403 می‌گیرد |
| `GET` | `/api/reporter/summary` | reporter | تعداد و مجموع مبالغ به تفکیک وضعیت |

## ساختار داده‌ها

### User

```json
{
  "id": 1,
  "name": "سارا محمدی",
  "email": "applicant@example.com",
  "role": "applicant",
  "credit_score": 120,
  "is_active": true,
  "created_at": "2026-01-01T10:00:00"
}
```

### LoanDetail

```json
{
  "id": 1,
  "applicant_id": 1,
  "applicant_name": "سارا محمدی",
  "amount": 6500000,
  "purpose": "هزینه آموزش تخصصی",
  "months_count": 12,
  "status": "SUBMITTED",
  "rejection_reason": null,
  "created_at": "2026-01-01T10:00:00",
  "updated_at": "2026-01-01T10:00:00",
  "guarantors": [
    {"id": 1, "name": "تضمین‌کننده اول", "national_code": "0000000001", "is_approved": false}
  ],
  "installments": [],
  "history": [
    {
      "id": 1,
      "old_status": null,
      "new_status": "SUBMITTED",
      "note": "ثبت درخواست",
      "changed_by": 1,
      "changed_by_name": "سارا محمدی",
      "created_at": "2026-01-01T10:00:00"
    }
  ]
}
```

## قرارداد و اثر مسیرها

| مسیر | ورودی و اعتبارسنجی | پاسخ موفق | تغییر داده |
|---|---|---|---|
| `POST /api/auth/register` | نام ۱ تا ۱۵۰ نویسه، ایمیل معتبر و یکتا، رمز ۸ تا ۷۲ بایت؛ نقش ارسالی پذیرفته نمی‌شود | `201 UserRead` با نقش applicant | ایجاد کاربر و هش bcrypt |
| `POST /api/auth/login` | ایمیل و رمز؛ ایمیل نادرست یا رمز غلط پاسخ یکسان `401` دارد | `200 LoginResponse` و JWT | بدون تغییر DB |
| `GET /api/auth/me` | توکن معتبر و کاربر فعال | `200 UserRead` | بدون تغییر DB |
| `POST /api/loans` | applicant؛ مبلغ صحیح مثبت و زیر سقف، هدف ۱ تا ۱۰۰۰ نویسه، مدت ۱ تا ۶۰، حداقل دو ضامن با کدهای ملی ۱۰ رقمی متمایز در همان پرونده | `201 LoanDetail` و شناسهٔ واقعی پرونده | درخواست، ضامن‌ها و رویداد اولیه در یک تراکنش |
| `GET /api/loans/mine` | applicant فعال | `200` فهرست پرونده‌های همان مالک | بدون تغییر DB |
| `GET /api/loans/{id}` | مالک، officer یا manager؛ شناسهٔ ناموجود `404` و غیرمالک `403` | `200 LoanDetail` | بدون تغییر DB |
| `PATCH /api/loans/{id}` | مالک applicant و وضعیت `NEEDS_FIX`؛ همان اعتبارسنجی `POST` | `200 LoanDetail` با همان شناسه و وضعیت `SUBMITTED` | اطلاعات، ضامن‌ها و تاریخچه در یک تراکنش |
| `GET /api/officer/loans` | officer یا manager؛ `status` اختیاری، `loan_id>0` اختیاری، `page>=1`، `1<=page_size<=100` | `200 LoanListResponse` | بدون تغییر DB؛ فیلترها قبل از شمارش و صفحه‌بندی اعمال می‌شوند |
| `PATCH /api/loans/{id}/status` | applicant/officer/manager؛ گذار مطابق ماشین وضعیت؛ یادداشت برای اصلاح و رد غیرخالی | `200 LoanDetail` یا `409` برای گذار غیرمجاز | تغییر وضعیت و تاریخچه در یک تراکنش |
| `POST /api/loans/{id}/pay` | فقط manager و فقط `APPROVED`؛ پرداخت تکراری `409` | `200 LoanDetail` در وضعیت `PAID` | وضعیت، تاریخچه و اقساط در یک تراکنش |
| `GET /api/loans/{id}/history` | مالک، officer یا manager؛ گزارش‌گر `403` می‌گیرد | `200` فهرست تاریخچه | بدون تغییر DB |
| `GET /api/reporter/summary` | فقط reporter | `200` جمع‌ها و تعداد همه وضعیت‌ها | بدون تغییر DB؛ جزئیات اشخاص در دسترس نیست |

در همه مسیرهای دارای توکن، نشست نامعتبر یا منقضی `401` و نقش نامجاز `403` می‌دهد. خطای اعتبارسنجی `422`، تعارض وضعیت `409` و خطای دسترسی DB `503` است. پاسخ‌های خطا پیام فارسی دارند و جزئیات SQL یا stack trace به کاربر برنمی‌گردد.

وضعیت‌های معتبر:

`SUBMITTED`، `UNDER_REVIEW`، `NEEDS_FIX`، `OFFICER_APPROVED`، `APPROVED`، `REJECTED`، `PAID`، `AUTO_ESCALATED`.

## نمونه ورودی‌ها

### ثبت نام

```json
POST /api/auth/register
{
  "name": "سارا محمدی",
  "email": "sara@example.com",
  "password": "<unique-password-of-at-least-8-characters>"
}
```

رمز عبور با bcrypt هش می‌شود. نقش applicant در سرور تعیین می‌شود.

### ورود

```json
POST /api/auth/login
{
  "email": "applicant@example.com",
  "password": "<password-configured-for-this-environment>"
}
```

```json
{
  "access_token": "<jwt>",
  "token_type": "bearer",
  "user": {"id": 1, "name": "سارا محمدی", "role": "applicant"}
}
```

### ثبت درخواست

```json
POST /api/loans
{
  "amount": 6500000,
  "purpose": "هزینه آموزش تخصصی",
  "months_count": 12,
  "guarantors": [
    {"name": "تضمین‌کننده اول", "national_code": "0000000001"},
    {"name": "تضمین‌کننده دوم", "national_code": "0000000002"}
  ]
}
```

### تغییر وضعیت

```json
PATCH /api/loans/1/status
{
  "new_status": "NEEDS_FIX",
  "note": "لطفاً توضیح هجوم هزینه کامل‌تر شود."
}
```

برای `NEEDS_FIX` و `REJECTED`، یادداشت اجباری است.

### گزارش‌گر

```json
GET /api/reporter/summary
```

```json
{
  "counts": {
    "SUBMITTED": 1,
    "UNDER_REVIEW": 0,
    "NEEDS_FIX": 0,
    "OFFICER_APPROVED": 1,
    "APPROVED": 0,
    "REJECTED": 0,
    "PAID": 1,
    "AUTO_ESCALATED": 0
  },
  "total_loans": 3,
  "total_amount": 29000000,
  "paid_amount": 9000000
}
```

## صفحه‌بندی

پاسخ `GET /api/officer/loans`:

```json
{
  "items": [],
  "total": 0,
  "page": 1,
  "page_size": 20
}
```

`status` اختیاری است و باید یکی از نام‌های انگلیسی وضعیت باشد.

## خطاها

| کد | معنی |
|---|---|
| `400` | ورودی نامعتبر یا درخواست ناقص |
| `401` | ورود نامعتبر یا توکن منقضی |
| `403` | نقش یا مالکیت مجاز نیست |
| `404` | منبع پیدا نشد |
| `409` | تغییر وضعیت مجاز نیست یا عملیات با وضعیت فعلی ناسازگار است |
| `422` | اعتبارسنجی فیلدها ناموفق بود |
| `500` | خطای داخلی؛ جزئیات فنی به کاربر نمایش داده نمی‌شود |
| `503` | دسترسی پایگاه داده موقتاً ناموفق است |

نمونه خطای فارسی:

```json
{"detail": "مبلغ درخواست از سقف مجاز شما بیشتر است."}
```

خطاهای اعتبارسنجی `422` نیز فارسی هستند و `detail` را به‌صورت فهرست برمی‌گردانند:

```json
{
  "detail": [
    {"field": "amount", "msg": "مقدار این فیلد باید یک عدد صحیح باشد."},
    {"field": "guarantors", "msg": "حداقل دو تضمین‌کننده لازم است."}
  ]
}
```
