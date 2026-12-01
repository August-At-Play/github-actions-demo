import os

from fastapi import FastAPI

app = FastAPI()


@app.get("/hello")
def hello():
    return {
        "message": "Hello from JUSTIS webinar demo",
        "version": os.getenv("APP_VERSION", "local"),
    }


@app.get("/health")
def health():
    return {"status": "ok"}
