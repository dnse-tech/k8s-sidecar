# Pinned to the exact interpreter the 2.1.2 release was built with, so the
# s390x leg matches the published amd64/arm64 children.
FROM python:3.14.0-alpine3.22 AS base

FROM base AS builder
# TARGETPLATFORM is automatically set by buildx (e.g. to "linux/s390x")
ARG TARGETPLATFORM
WORKDIR /app
COPY        src/ /app/
# No musllinux wheels exist for s390x, so every native extension is compiled
# from source. constraints.txt freezes the dependency set to the versions the
# released amd64/arm64 legs resolved to; those also stay within the MSRV of the
# Rust toolchain Alpine 3.22 ships (1.87), which the newest ones no longer do.
RUN case "$TARGETPLATFORM" in \
        "linux/s390x") apk add --no-cache gcc g++ musl-dev libffi-dev openssl-dev cargo; \
                       export PIP_CONSTRAINT=/app/constraints.txt ;; \
        *) apk add --no-cache gcc ;; \
    esac && \
    python -m venv .venv && .venv/bin/pip install --no-cache-dir -U pip setuptools && \
	.venv/bin/pip install --no-cache-dir -r requirements.txt && \
    rm requirements.txt constraints.txt && \
	find /app/.venv \( -type d -a -name test -o -name tests \) -o \( -type f -a -name '*.pyc' -o -name '*.pyo' \) -exec rm -rf '{}' \+


FROM base
ARG TARGETPLATFORM
# The source-compiled extensions link against the shared runtime libs.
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
