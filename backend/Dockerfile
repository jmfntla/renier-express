# syntax=docker/dockerfile:1
#
# Renier Express backend image.
# Build context = the `backend/` directory:  docker build -t renier-api backend
#
# Carries BOTH runtimes the app needs at run time:
#   - Node 22 (NestJS REST + Socket.IO)
#   - Python 3.11 + the ML stack (DBSCAN / OR-Tools / Prophet / XGBoost),
#     invoked by ai.service.ts / route.service.ts via `python3 python/<script>.py`.
# The heavy ML wheels are built on the CI runner, never on the VPS.

# ---- Node build stage -------------------------------------------------------
FROM node:22-bookworm-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY tsconfig.json tsconfig.build.json nest-cli.json ./
COPY src ./src
RUN npm run build && npm prune --omit=dev

# ---- Python deps stage ------------------------------------------------------
# requirements.txt is pinned to cp311 wheels; python:3.11 matches the runtime.
FROM python:3.11-slim-bookworm AS pydeps
COPY python/requirements.txt /tmp/requirements.txt
RUN pip install --no-cache-dir --prefix=/pyroot -r /tmp/requirements.txt

# ---- Runtime stage ----------------------------------------------------------
FROM node:22-bookworm-slim AS runtime
ENV NODE_ENV=production \
    PORT=3000 \
    PYTHONPATH=/usr/local/lib/python3.11/site-packages \
    PYTHONDONTWRITEBYTECODE=1
# python3 = 3.11 on bookworm; libgomp1 is the OpenMP runtime xgboost/ortools need.
RUN apt-get update && apt-get install -y --no-install-recommends \
      python3 libgomp1 \
    && rm -rf /var/lib/apt/lists/*
COPY --from=pydeps /pyroot /usr/local
WORKDIR /app
COPY --from=build /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY python ./python
# DB migrations + seed run in this image via `railway run node scripts/migrate.js`
# (plain JS — pg/bcryptjs are prod deps, no ts-node needed).
COPY db ./db
COPY scripts/migrate.js scripts/seed-postgres.js ./scripts/
EXPOSE 3000
# Cheap, public, no-auth liveness probe (AppController GET /health).
HEALTHCHECK --interval=30s --timeout=5s --start-period=45s --retries=3 \
  CMD node -e "require('http').get('http://127.0.0.1:'+(process.env.PORT||3000)+'/health',r=>process.exit(r.statusCode===200?0:1)).on('error',()=>process.exit(1))"
CMD ["node", "dist/main"]
