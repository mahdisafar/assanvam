from datetime import date, datetime
from typing import Annotated

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, model_validator

from ..models.loan import LoanStatus
from .history import HistoryRead


class GuarantorCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=150)]
    national_code: Annotated[str, Field(pattern=r"^[0-9]{10}$")]


class GuarantorRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    name: str
    national_code: str
    is_approved: bool


class LoanCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    amount: Annotated[int, Field(strict=True, gt=0)]
    purpose: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=1000)]
    months_count: Annotated[int, Field(strict=True, ge=1, le=60)]
    guarantors: list[GuarantorCreate] = Field(min_length=2)

    @model_validator(mode="after")
    def validate_unique_guarantors(self) -> "LoanCreate":
        codes = [guarantor.national_code for guarantor in self.guarantors]
        if len(set(codes)) != len(codes):
            raise ValueError("کد ملی ضامنان نباید تکراری باشد.")
        return self


class InstallmentRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    amount: int
    due_date: date
    is_paid: bool
    paid_at: datetime | None


class LoanDetail(BaseModel):
    id: int
    applicant_id: int
    applicant_name: str
    amount: int
    purpose: str
    months_count: int
    status: LoanStatus
    rejection_reason: str | None
    created_at: datetime
    updated_at: datetime
    guarantors: list[GuarantorRead]
    installments: list[InstallmentRead]
    history: list[HistoryRead]


class LoanListResponse(BaseModel):
    items: list[LoanDetail]
    total: int
    page: int
    page_size: int
