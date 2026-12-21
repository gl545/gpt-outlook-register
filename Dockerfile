# syntax=docker/dockerfile:1

# ── 阶段 1：取官方 Node 运行时 ──────────────────────────────────────────────
# sentinel_quickjs.py 每次取 Sentinel Token 都会 spawn `node openai_sentinel_quickjs.js`，
# 没有 node 只能走纯 Python PoW，OTP 会被 OpenAI 静默丢弃，所以镜像内置 Node 20。
FROM node:20-slim AS node

# ── 阶段 2：Python 运行时 ───────────────────────────────────────────────────
FROM python:3.11-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    TZ=Asia/Shanghai

# tzdata 让 TZ=Asia/Shanghai 生效（日志/时间显示为北京时间）
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends tzdata \
    && rm -rf /var/lib/apt/lists/*

COPY --from=node /usr/local/bin/node /usr/local/bin/node

WORKDIR /app

# 依赖单独一层：只改业务代码时不会触发重装
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

# 数据目录（SQLite 号池 + 运行日志），docker-compose 里挂载卷持久化
RUN mkdir -p /data/logs
ENV WEBUI_DB_PATH=/data/webui.db \
    WEBUI_LOG_DIR=/data/logs \
    OPENAI_SENTINEL_NODE_PATH=/usr/local/bin/node

EXPOSE 8765

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD python -c "import sys, urllib.request; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8765/api/health', timeout=3).status == 200 else 1)"

CMD ["python", "start_webui.py", "--host", "0.0.0.0", "--port", "8765", "--no-browser"]
