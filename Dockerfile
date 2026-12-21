# syntax=docker/dockerfile:1

ARG PYTHON_VERSION=3.14

# ---------------------------------------------------------------------------
# Builder: resolve and install dependencies into /app/.venv with uv
# ---------------------------------------------------------------------------
FROM python:${PYTHON_VERSION}-slim AS builder

COPY --from=ghcr.io/astral-sh/uv:0.9 /uv /uvx /bin/

ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=0 \
    UV_PROJECT_ENVIRONMENT=/app/.venv

WORKDIR /app

# Install only third-party dependencies first so this layer is cached
# until pyproject.toml / uv.lock change.
RUN --mount=type=cache,target=/root/.cache/uv \
    --mount=type=bind,source=pyproject.toml,target=pyproject.toml \
    --mount=type=bind,source=uv.lock,target=uv.lock \
    uv sync --locked --no-dev --no-install-project

# ---------------------------------------------------------------------------
# Runtime: slim image with the venv + application code, no uv, non-root
# ---------------------------------------------------------------------------
FROM python:${PYTHON_VERSION}-slim AS runtime

ENV PATH="/app/.venv/bin:${PATH}" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    DJANGO_SETTINGS_MODULE=openerp.settings

# Unprivileged runtime user. Code and venv stay root-owned (read-only for "app").
RUN groupadd --system app \
    && useradd --system --gid app --create-home --home-dir /home/app app

COPY --from=builder /app/.venv /app/.venv
COPY --chmod=755 docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh

WORKDIR /app/openerp
COPY openerp/ ./

# Static files are collected at build time (no DB access needed).
RUN DJANGO_SECRET_KEY=collectstatic-only python manage.py collectstatic --noinput

USER app

EXPOSE 8080

ENTRYPOINT ["docker-entrypoint.sh"]
CMD ["gunicorn", "openerp.wsgi:application", "--bind", "0.0.0.0:8080", "--workers", "3", "--access-logfile", "-"]
