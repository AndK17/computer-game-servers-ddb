FROM node:22.14.0-bookworm-slim AS client
WORKDIR /build/client
COPY src/client/package.json src/client/package-lock.json ./
RUN npm ci
COPY src/client/ ./
ARG VITE_APP_NAME="Игровая платформа"
ENV VITE_APP_NAME=$VITE_APP_NAME
RUN npm run build

FROM python:3.11.11-slim-bookworm AS python-deps
WORKDIR /build
COPY src/server/requirements.lock ./
RUN python -m venv /opt/venv && /opt/venv/bin/pip install --no-cache-dir --require-hashes -r requirements.lock

FROM python:3.11.11-slim-bookworm
ENV PATH="/opt/venv/bin:$PATH" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    GAME_API_HOST=0.0.0.0 \
    GAME_API_STATIC_DIR=/app/static
RUN groupadd --system app && useradd --system --gid app --home-dir /app app
WORKDIR /app
COPY --from=python-deps /opt/venv /opt/venv
COPY --from=client /build/client/dist /app/static
COPY src/server/app /app/app
USER app
EXPOSE 8000
CMD ["python", "-m", "app"]
