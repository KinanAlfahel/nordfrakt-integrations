from fastapi.testclient import TestClient
from main import app

client = TestClient(app)


def test_active_company():
    response = client.get("/companies/550199-0013")
    assert response.status_code == 200
    assert response.json() == {
        "organisationNumber": "550199-0013",
        "name": "Nordic Paper Test AB",
        "active": True,
    }


def test_inactive_company():
    assert client.get("/companies/550197-0015").json()["active"] is False


def test_unknown_company():
    assert client.get("/companies/550196-0000").status_code == 404


def test_wrong_format():
    assert client.get("/companies/123").status_code == 422
