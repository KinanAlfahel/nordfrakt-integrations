"""Simulated company register: is this a real, active company?"""

from typing import Annotated

from fastapi import FastAPI, HTTPException, Path
from pydantic import BaseModel

app = FastAPI(title="Company register (simulated)")

OrganisationNumber = Annotated[str, Path(pattern=r"^\d{6}-\d{4}$", examples=["550199-0013"])]


class Company(BaseModel):
    organisationNumber: str
    name: str
    active: bool


# Made-up companies. The numbers can't belong to a real company.
COMPANIES = {
    company.organisationNumber: company
    for company in [
        Company(organisationNumber="550199-0013", name="Nordic Paper Test AB", active=True),
        Company(organisationNumber="550198-0014", name="Fjord Transport Test AB", active=True),
        Company(organisationNumber="550197-0015", name="Closed Company Test AB", active=False),
    ]
}


@app.get("/companies/{number}")
def get_company(number: OrganisationNumber) -> Company:
    if number not in COMPANIES:
        raise HTTPException(404, "Company not found")
    return COMPANIES[number]
