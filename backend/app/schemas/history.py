from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field, field_validator

from ..models.loan import LoanStatus


class HistoryRead(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    old_status: LoanStatus | None
    new_status: LoanStatus
    note: str | None
    changed_by: int | None
    changed_by_name: str | None
    created_at: datetime


class StatusChangeRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    new_status: LoanStatus
    note: str | None = Field(default=None, max_length=1000)

    @field_validator("note")
    @classmethod
    def trim_note(cls, value: str | None) -> str | None:
        return value.strip() if value is not None else None
