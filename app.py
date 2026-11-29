import json
import logging
import os
import signal
import sys
import time

from flask import Flask, Response, jsonify, request
from prometheus_client import Counter, Histogram, generate_latest, CONTENT_TYPE_LATEST


APP_VERSION = os.getenv("APP_VERSION", "1.0.0")
PORT = int(os.getenv("PORT", "8080"))
LOG_LEVEL = os.getenv("LOG_LEVEL", "INFO").upper()
ENVIRONMENT = os.getenv("ENVIRONMENT", "development")

app = Flask(__name__)

REQUEST_COUNT = Counter(
    "app_requests_total",
    "Total number of HTTP requests",
    ["method", "path", "status"],
)

ERROR_COUNT = Counter(
    "app_errors_total",
    "Total number of HTTP error responses",
    ["method", "path", "status"],
)

REQUEST_LATENCY = Histogram(
    "app_request_latency_seconds",
    "HTTP request latency in seconds",
    ["method", "path"],
)


class JsonFormatter(logging.Formatter):
    def format(self, record):
        return json.dumps(
            {
                "timestamp": self.formatTime(record),
                "level": record.levelname,
                "message": record.getMessage(),
                "environment": ENVIRONMENT,
            }
        )


handler = logging.StreamHandler(sys.stdout)
handler.setFormatter(JsonFormatter())

logger = logging.getLogger("devops-app")
logger.setLevel(LOG_LEVEL)
logger.handlers.clear()
logger.addHandler(handler)
logger.propagate = False


@app.before_request
def start_timer():
    request.start_time = time.perf_counter()


@app.after_request
def record_metrics(response):
    path = request.path
    method = request.method
    status = str(response.status_code)

    duration = time.perf_counter() - request.start_time

    REQUEST_COUNT.labels(method=method, path=path, status=status).inc()
    REQUEST_LATENCY.labels(method=method, path=path).observe(duration)

    if response.status_code >= 400:
        ERROR_COUNT.labels(method=method, path=path, status=status).inc()

    logger.info(
        json.dumps(
            {
                "method": method,
                "path": path,
                "status": response.status_code,
                "latency_seconds": round(duration, 6),
            }
        )
    )

    return response


@app.route("/")
def home():
    return jsonify(
        {
            "message": "Hello from DevOps Task!",
            "status": "running",
            "version": APP_VERSION,
        }
    )


@app.route("/health")
def health():
    return jsonify(
        {
            "status": "healthy",
            "environment": ENVIRONMENT,
        }
    )


@app.route("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


def handle_sigterm(signum, frame):
    logger.info("SIGTERM received, shutting down gracefully")
    sys.exit(0)


signal.signal(signal.SIGTERM, handle_sigterm)


if __name__ == "__main__":
    logger.info(
        f"Starting DevOps application version {APP_VERSION} "
        f"in {ENVIRONMENT} environment on port {PORT}"
    )

    app.run(host="0.0.0.0", port=PORT)