import pytest
from fastapi.testclient import TestClient
from main import app, bookings, simulation

client = TestClient(app)

INVOICE = {
    "invoiceNumber": "A-1001",
    "supplierId": "supplier-a",
    "organisationNumber": "550199-0013",
    "dueDate": "2027-02-03",
    "currency": "SEK",
    "totalToPay": 12240.00,
}


@pytest.fixture(autouse=True)
def empty_erp():
    bookings.clear()
    simulation.down = False


def test_book_invoice():
    response = client.post("/invoices", json=INVOICE)
    assert response.status_code == 201
    assert response.json()["status"] == "booked"


def test_same_invoice_twice():
    first = client.post("/invoices", json=INVOICE).json()
    second = client.post("/invoices", json=INVOICE)
    assert second.status_code == 409
    assert second.json()["detail"]["bookingId"] == first["bookingId"]


def test_same_number_from_another_supplier():
    client.post("/invoices", json=INVOICE)
    other = client.post("/invoices", json=INVOICE | {"supplierId": "supplier-b"})
    assert other.status_code == 201


def test_cancel_and_book_again():
    booking = client.post("/invoices", json=INVOICE).json()
    cancelled = client.post(f"/invoices/{booking['bookingId']}/cancel")
    assert cancelled.json()["status"] == "cancelled"
    assert client.post("/invoices", json=INVOICE).status_code == 201


def test_cancel_unknown_booking():
    assert client.post("/invoices/nothing/cancel").status_code == 404


def test_erp_down():
    client.put("/simulation", json={"down": True})
    assert client.post("/invoices", json=INVOICE).status_code == 503
    client.put("/simulation", json={"down": False})
    assert client.post("/invoices", json=INVOICE).status_code == 201


def test_bad_invoice():
    assert client.post("/invoices", json=INVOICE | {"totalToPay": -1}).status_code == 422
