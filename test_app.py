import pytest

from app import app


@pytest.fixture
def client():
    app.config["TESTING"] = True

    with app.test_client() as client:
        yield client


def test_homepage(client):
    response = client.get("/")

    assert response.status_code == 200

    data = response.get_json()

    assert data["message"] == "Hello from DevOps Task!"
    assert data["status"] == "running"
    assert "version" in data


def test_health(client):
    response = client.get("/health")

    assert response.status_code == 200

    data = response.get_json()

    assert data["status"] == "healthy"
    assert "environment" in data


def test_metrics(client):
    response = client.get("/metrics")

    assert response.status_code == 200
    assert b"app_requests_total" in response.data
    assert b"app_errors_total" in response.data
    assert b"app_request_latency_seconds" in response.data


def test_not_found(client):
    response = client.get("/does-not-exist")

    assert response.status_code == 404
