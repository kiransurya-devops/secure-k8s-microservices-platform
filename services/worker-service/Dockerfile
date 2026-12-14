# syntax=docker/dockerfile:1
# Build context is services/ so the shared package can be copied in.
ARG PYTHON_IMAGE=python:3.13-alpine3.23

# hadolint ignore=DL3006
FROM ${PYTHON_IMAGE} AS build
COPY worker-service/requirements.txt /tmp/requirements.txt
RUN python -m venv /venv \
 && /venv/bin/pip install --no-cache-dir --require-hashes --only-binary=:all: -r /tmp/requirements.txt \
 && /venv/bin/pip uninstall -y pip

# hadolint ignore=DL3006
FROM ${PYTHON_IMAGE} AS runtime
# Pick up OS security fixes and remove package installers that are not needed at run time.
RUN apk upgrade --no-cache \
 && pip uninstall -y pip \
 && rm -rf /usr/local/lib/python3.13/ensurepip \
 && addgroup -S -g 10001 app && adduser -S -D -H -u 10001 -G app app
WORKDIR /srv
COPY --from=build /venv /venv
COPY common/platform_common ./platform_common
COPY worker-service/app ./app
ENV PATH="/venv/bin:$PATH" PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
USER 10001:10001
EXPOSE 8080 9100
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s \
  CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/healthz', timeout=2)"]
CMD ["python", "-m", "app.main"]
