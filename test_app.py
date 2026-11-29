from app import app


def test_homepage():
    client = app.test_client()

    response = client.get("/")

    assert response.status_code == 200
    assert b"Hello from Hasnat's DevOps App - Version 2!" in response.data