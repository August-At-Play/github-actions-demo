from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_hello(monkeypatch):
    monkeypatch.delenv("APP_VERSION", raising=False)
    response = client.get("/hello")
    assert response.status_code == 200
    assert response.json() == {
        "message": "Hello from JUSTIS webinar demo",
        "version": "local",
    }

    monkeypatch.setenv("APP_VERSION", "demo-commit-sha")
    assert client.get("/hello").json()["version"] == "demo-commit-sha"


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}
