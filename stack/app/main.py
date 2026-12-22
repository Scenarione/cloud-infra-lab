import os
import socket
import time
from contextlib import asynccontextmanager
from typing import Literal

import psycopg
from fastapi import FastAPI, HTTPException, Request, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Gauge, Histogram, generate_latest
from pydantic import BaseModel, Field

DATABASE_URL = os.environ["DATABASE_URL"]
APP_ENV = os.getenv("APP_ENV", "production")
START_TIME = time.time()

HTTP_REQUESTS = Counter(
    "app_http_requests_total",
    "Total HTTP requests served by edge-api",
    ["method", "path", "status"],
)
HTTP_LATENCY = Histogram(
    "app_http_request_duration_seconds",
    "HTTP request latency in seconds",
    ["method", "path"],
)
DB_UP = Gauge("app_db_up", "PostgreSQL connectivity status (1=up, 0=down)")


def init_db() -> None:
    last_err: Exception | None = None
    for _ in range(15):
        try:
            with psycopg.connect(DATABASE_URL, connect_timeout=3) as conn:
                with conn.cursor() as cur:
                    cur.execute(
                        """
                        CREATE TABLE IF NOT EXISTS infra_events (
                            id SERIAL PRIMARY KEY,
                            source VARCHAR(64) NOT NULL,
                            severity VARCHAR(16) NOT NULL,
                            message TEXT NOT NULL,
                            created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
                        );
                        """
                    )
                conn.commit()
            DB_UP.set(1)
            return
        except Exception as exc:
            last_err = exc
            DB_UP.set(0)
            time.sleep(1)
    raise RuntimeError(f"Database initialization failed: {last_err}")


@asynccontextmanager
async def lifespan(_: FastAPI):
    init_db()
    yield


app = FastAPI(title="Cloud Edge Infra API", version="1.0.0", lifespan=lifespan)


class EventIn(BaseModel):
    source: str = Field(..., min_length=1, max_length=64)
    severity: Literal["info", "warn", "critical"] = "info"
    message: str = Field(..., min_length=1, max_length=500)


@app.middleware("http")
async def record_metrics(request: Request, call_next):
    start = time.perf_counter()
    response = await call_next(request)
    elapsed = time.perf_counter() - start
    path = request.url.path
    if path != "/metrics":
        HTTP_REQUESTS.labels(request.method, path, str(response.status_code)).inc()
        HTTP_LATENCY.labels(request.method, path).observe(elapsed)
    return response


@app.get("/")
def root():
    return {
        "service": "cloud-infra-lab-api",
        "environment": APP_ENV,
        "host": socket.gethostname(),
        "uptime_seconds": round(time.time() - START_TIME, 2),
    }


@app.get("/healthz")
def healthz():
    try:
        with psycopg.connect(DATABASE_URL, connect_timeout=2) as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT 1;")
                cur.fetchone()
        DB_UP.set(1)
        return {"status": "ok", "database": "connected"}
    except Exception as exc:
        DB_UP.set(0)
        raise HTTPException(status_code=503, detail=f"database unreachable: {exc}")


@app.get("/api/events")
def list_events(limit: int = 20):
    bounded = max(1, min(limit, 100))
    with psycopg.connect(DATABASE_URL, connect_timeout=3) as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT id, source, severity, message, created_at
                FROM infra_events
                ORDER BY id DESC
                LIMIT %s;
                """,
                (bounded,),
            )
            rows = cur.fetchall()
    return {
        "count": len(rows),
        "events": [
            {
                "id": r[0],
                "source": r[1],
                "severity": r[2],
                "message": r[3],
                "created_at": r[4].isoformat(),
            }
            for r in rows
        ],
    }


@app.post("/api/events", status_code=201)
def create_event(payload: EventIn):
    with psycopg.connect(DATABASE_URL, connect_timeout=3) as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                INSERT INTO infra_events (source, severity, message)
                VALUES (%s, %s, %s)
                RETURNING id, created_at;
                """,
                (payload.source, payload.severity, payload.message),
            )
            event_id, created_at = cur.fetchone()
        conn.commit()
    return {
        "id": event_id,
        "source": payload.source,
        "severity": payload.severity,
        "message": payload.message,
        "created_at": created_at.isoformat(),
    }


@app.get("/metrics")
def metrics():
    return Response(content=generate_latest(), media_type=CONTENT_TYPE_LATEST)
