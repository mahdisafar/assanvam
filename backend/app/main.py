import logging
from time import perf_counter
from contextlib import asynccontextmanager

from apscheduler.schedulers.background import BackgroundScheduler
from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy.exc import SQLAlchemyError
from starlette.exceptions import HTTPException as StarletteHTTPException

from .core.config import settings
from .routers import auth, loans, officer, reporter
from .services.scheduler import auto_escalate_overdue_loans

logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
    scheduler = BackgroundScheduler(
        timezone=settings.SCHEDULER_TIMEZONE,
        job_defaults={
            "coalesce": True,
            "max_instances": 1,
            "misfire_grace_time": 3600,
        },
    )
    if settings.AUTO_ESCALATION_ENABLED:
        scheduler.add_job(
            auto_escalate_overdue_loans,
            trigger="interval",
            hours=1,
            id="auto-escalate-overdue-loans",
            replace_existing=True,
            max_instances=1,
            coalesce=True,
        )
    scheduler.start()
    try:
        yield
    finally:
        scheduler.shutdown(wait=True)


app = FastAPI(
    title="Student Loan Fund API",
    version="1.0.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"] if settings.CORS_ALLOW_ALL_ORIGINS else settings.CORS_ORIGINS,
    allow_credentials=not settings.CORS_ALLOW_ALL_ORIGINS,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def log_request_summary(request: Request, call_next):
    started = perf_counter()
    response = await call_next(request)
    duration_ms = (perf_counter() - started) * 1000
    safe_path = _safe_route_path(request)
    logger.info(
        "http_request method=%s path=%s status=%d duration_ms=%.2f",
        request.method,
        safe_path,
        response.status_code,
        duration_ms,
    )
    return response


def _safe_route_path(request: Request) -> str:
    path = getattr(request.scope.get("route"), "path", "/")
    if request.scope.get("path", "").startswith("/api/") and not path.startswith("/api/"):
        return f"/api{path}"
    return path


@app.exception_handler(RequestValidationError)
async def validation_exception_handler(request: Request, exc: RequestValidationError) -> JSONResponse:
    message_by_type = {
        "missing": "این فیلد الزامی است.",
        "extra": "ارسال فیلد اضافه در این درخواست مجاز نیست.",
        "int_parsing": "یک عدد صحیح معتبر وارد کنید.",
        "int_type": "مقدار این فیلد باید یک عدد صحیح باشد.",
        "float_parsing": "یک عدد معتبر وارد کنید.",
        "string_type": "مقدار این فیلد باید متن باشد.",
        "bool_parsing": "مقدار این فیلد باید بله یا خیر باشد.",
        "greater_than": "مقدار این فیلد باید بزرگ‌تر از صفر باشد.",
        "greater_than_equal": "مقدار این فیلد کمتر از حد مجاز است.",
        "less_than_equal": "مقدار این فیلد بیشتر از حد مجاز است.",
        "too_short": "مقدار این فیلد کوتاه‌تر از حد مجاز است.",
        "too_long": "مقدار این فیلد بلندتر از حد مجاز است.",
        "string_pattern_mismatch": "قالب مقدار واردشده معتبر نیست.",
        "enum": "گزینه انتخاب‌شده معتبر نیست.",
        "value_error": "مقدار واردشده معتبر نیست.",
    }
    errors = []
    for error in exc.errors():
        location = [str(part) for part in error.get("loc", ()) if part not in {"body", "query", "path"}]
        message = message_by_type.get(error.get("type"), "ورودی نامعتبر است.")
        if error.get("type") == "value_error":
            context_error = (error.get("ctx") or {}).get("error")
            if isinstance(context_error, str) and any("\u0600" <= char <= "\u06ff" for char in context_error):
                message = context_error
            elif location and location[-1] == "email":
                message = "قالب ایمیل واردشده معتبر نیست."
        errors.append({"field": ".".join(location) or "body", "msg": message})
    return JSONResponse(status_code=422, content={"detail": errors})


@app.exception_handler(StarletteHTTPException)
async def http_exception_handler(request: Request, exc: StarletteHTTPException) -> JSONResponse:
    detail = exc.detail
    if detail == "Not Found":
        detail = "آدرس موردنظر پیدا نشد."
    elif detail == "Method Not Allowed":
        detail = "روش ارسال درخواست برای این آدرس مجاز نیست."
    return JSONResponse(
        status_code=exc.status_code,
        content={"detail": detail},
        headers=exc.headers,
    )


@app.exception_handler(SQLAlchemyError)
async def database_exception_handler(request: Request, exc: SQLAlchemyError) -> JSONResponse:
    logger.error("Database request failed for route %s", _safe_route_path(request))
    return JSONResponse(
        status_code=503,
        content={"detail": "خطا در دسترسی به پایگاه داده؛ لطفاً دوباره تلاش کنید."},
    )


@app.exception_handler(Exception)
async def generic_exception_handler(request: Request, exc: Exception) -> JSONResponse:
    logger.error("Unhandled request failure for route %s", _safe_route_path(request))
    return JSONResponse(
        status_code=500,
        content={"detail": "خطای غیرمنتظره‌ای رخ داد؛ لطفاً دوباره تلاش کنید."},
    )


@app.get("/api/health", tags=["health"])
def health() -> dict[str, str]:
    return {"status": "ok"}


app.include_router(auth.router, prefix="/api")
app.include_router(loans.router, prefix="/api")
app.include_router(officer.router, prefix="/api")
app.include_router(reporter.router, prefix="/api")
