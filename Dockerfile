# Pinned to the exact interpreter the 2.1.2 release was built with, so the
# s390x leg matches the published amd64/arm64 children.
FROM python:3.14.0-alpine3.22 AS base

FROM base AS builder
# TARGETPLATFORM is automatically set by buildx (e.g. to "linux/s390x")
ARG TARGETPLATFORM
WORKDIR /app
RUN python -m venv .venv && .venv/bin/pip install --no-cache-dir -U pip setuptools
COPY        src/ /app/
# No musllinux wheels are published for s390x, so every native extension
# (incl. the Rust-based pydantic-core) is compiled from source here.
RUN case "$TARGETPLATFORM" in \
        "linux/s390x") apk add --no-cache gcc g++ musl-dev libffi-dev openssl-dev cargo ;; \
        *) apk add --no-cache gcc ;; \
    esac && \
	.venv/bin/pip install --no-cache-dir -r requirements.txt && \
    rm requirements.txt && \
	find /app/.venv \( -type d -a -name test -o -name tests \) -o \( -type f -a -name '*.pyc' -o -name '*.pyo' \) -exec rm -rf '{}' \+


FROM base
ARG TARGETPLATFORM
# Source-compiled extensions link against the shared runtime libs.
RUN case "$TARGETPLATFORM" in \
        "linux/s390x") apk add --no-cache libgcc libstdc++ ;; \
    esac
LABEL org.opencontainers.image.source=https://github.com/kiwigrid/k8s-sidecar
LABEL org.opencontainers.image.description="K8s sidecar image to collect configmaps and secrets as files"
LABEL org.opencontainers.image.licenses=MIT
ENV         PYTHONUNBUFFERED=1
WORKDIR /app
COPY --from=builder /app /app
ENV PATH="/app/.venv/bin:$PATH"
# Use the nobody user's numeric UID/GID to satisfy MustRunAsNonRoot PodSecurityPolicies
# https://kubernetes.io/docs/concepts/policy/pod-security-policy/#users-and-groups
USER        65534:65534
CMD         [ "python", "-u", "/app/sidecar.py" ]
