from pydantic import BaseModel, Field


class ReporterSummary(BaseModel):
    counts: dict[str, int] = Field(min_length=8, max_length=8)
    total_amount: int = Field(ge=0)
    total_loans: int = Field(ge=0)
    paid_amount: int = Field(ge=0)
