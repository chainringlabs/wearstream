# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
# WearStream image: a supervisor daemon that captures raw Whoop and Garmin Connect data.
# Stage 1 builds the virtual environment with uv; stage 2 is Chainguard's distroless Python.
#
# Base images come from chainringlabs/base-images: signature-verified copies of
# cgr.dev/chainguard/python, held back 3 days (`aged`). Both tags move together
# from the same daily record, so the builder's venv matches the runtime Python.

# =============================================================================
# Stage 1: builder
# =============================================================================
# @spec DELIVERY-IMAGE-001, DELIVERY-IMAGE-002, DELIVERY-IMAGE-003
FROM ghcr.io/chainringlabs/base/python-dev:aged@sha256:b56b8f9f1bf6b1c8431de5611ce639e936495230bc130d18ce3f41e8a2cc4f9d AS builder

USER root
WORKDIR /app

COPY --from=ghcr.io/astral-sh/uv:0.14.0@sha256:63f073253f2826c7776cfd6072c08003422c4ada0ed87c7edc734ad2358f2c7f /uv /usr/local/bin/uv

# uv must use the image's own Python, never download one (the venv's interpreter link has to
# resolve in the runtime image too).
ENV UV_PROJECT_ENVIRONMENT=/app/.venv \
    UV_PYTHON_DOWNLOADS=never \
    UV_LINK_MODE=copy \
    UV_COMPILE_BYTECODE=1

# tini is PID 1 in the runtime image (the supervisor spawns process groups).
RUN apk add --no-cache tini=0.19.0-r27

# Dependency layer first, so source changes don't reinstall third-party packages.
COPY pyproject.toml uv.lock ./
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-dev --no-install-project

# Then the project itself, installed non-editable so the runtime needs only the venv.
COPY README.md ./
COPY src ./src
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --frozen --no-dev --no-editable

# =============================================================================
# Stage 2: runtime (distroless: no shell, no package manager)
# =============================================================================
# @spec DELIVERY-IMAGE-004, DELIVERY-IMAGE-005, DELIVERY-IMAGE-006, DELIVERY-IMAGE-007
# @spec DELIVERY-IMAGE-008, DELIVERY-IMAGE-009
FROM ghcr.io/chainringlabs/base/python:aged@sha256:5e04c143c732c2d329d4602ecda2a8939ec5f4928109e55e4f468fb45ec3fa5b

LABEL org.opencontainers.image.title="wearstream" \
      org.opencontainers.image.description="Self-hosted capture of your raw Whoop and Garmin Connect data" \
      org.opencontainers.image.licenses="MIT"

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    HOME=/tmp \
    PATH="/app/.venv/bin:$PATH"

COPY --from=builder /usr/bin/tini /usr/bin/tini
COPY --from=builder /var/lib/db/sbom/tini-0.19.0-r27.spdx.json /var/lib/db/sbom/tini-0.19.0-r27.spdx.json
COPY --from=builder /app/.venv /app/.venv

USER nonroot
WORKDIR /app

HEALTHCHECK --interval=30s --timeout=10s --start-period=120s --retries=3 CMD ["wearstream", "healthcheck"]

ENTRYPOINT ["/usr/bin/tini", "--", "wearstream"]
CMD ["daemon"]
