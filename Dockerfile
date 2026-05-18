FROM python:3.11-slim AS builder

WORKDIR /build
COPY pyproject.toml .
COPY src/ src/

RUN pip install --no-cache-dir --prefix=/install .


FROM python:3.11-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
        tzdata \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --shell /bin/false aegis

COPY --from=builder /install /usr/local

WORKDIR /app

COPY scripts/healthcheck.py /app/healthcheck.py
COPY deploy/entrypoint.sh /app/entrypoint.sh
RUN chmod +x /app/entrypoint.sh

RUN mkdir -p /app/state /app/logs /app/logs/incidents /app/config \
    && chown -R aegis:aegis /app/state /app/logs /app/config

USER aegis

ENV TZ=UTC \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

HEALTHCHECK --interval=30s --timeout=10s --retries=3 --start-period=20s \
    CMD python /app/healthcheck.py

ENTRYPOINT ["/app/entrypoint.sh"]
