"""Simulated ERP: books supplier invoices and can cancel a booking."""

from datetime import date
from decimal import Decimal
from threading import Lock
from typing import Literal
from uuid import uuid4

from fastapi import Depends, FastAPI, HTTPException
from pydantic import BaseModel, Field

app = FastAPI(title="ERP (simulated)")


class Invoice(BaseModel):
    invoiceNumber: str = Field(min_length=1, examples=["A-1001"])
    supplierId: str = Field(min_length=1, examples=["supplier-a"])
    organisationNumber: str = Field(pattern=r"^\d{6}-\d{4}$", examples=["550199-0013"])
    dueDate: date = Field(examples=["2027-02-03"])
    currency: str = Field(pattern=r"^[A-Z]{3}$", examples=["SEK"])
    totalToPay: Decimal = Field(ge=0, decimal_places=2, examples=[12240.00])


class Booking(Invoice):
    bookingId: str
    status: Literal["booked", "cancelled"]


class Simulation(BaseModel):
    down: bool


bookings: dict[str, Booking] = {}
simulation = Simulation(down=False)
lock = Lock()


def erp_is_up() -> None:
    if simulation.down:
        raise HTTPException(503, "The ERP is down (simulated)")


@app.post("/invoices", status_code=201, dependencies=[Depends(erp_is_up)])
def book_invoice(invoice: Invoice) -> Booking:
    # The lock makes sure two requests at the same time can't book the same invoice.
    with lock:
        for booking in bookings.values():
            same = (booking.supplierId, booking.invoiceNumber) == (invoice.supplierId, invoice.invoiceNumber)
            if same and booking.status == "booked":
                raise HTTPException(409, {"message": "Already booked", "bookingId": booking.bookingId})
        booking = Booking(**invoice.model_dump(), bookingId=uuid4().hex[:8], status="booked")
        bookings[booking.bookingId] = booking
        return booking


@app.get("/invoices", dependencies=[Depends(erp_is_up)])
def list_invoices() -> list[Booking]:
    return list(bookings.values())


@app.post("/invoices/{booking_id}/cancel", dependencies=[Depends(erp_is_up)])
def cancel_invoice(booking_id: str) -> Booking:
    with lock:
        if booking_id not in bookings:
            raise HTTPException(404, "Booking not found")
        bookings[booking_id].status = "cancelled"
        return bookings[booking_id]


@app.put("/simulation")
def set_simulation(settings: Simulation) -> Simulation:
    simulation.down = settings.down
    return simulation
