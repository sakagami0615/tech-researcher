# worker：① 収集 ③ 検証・検査 ⑤ 投稿を動かすコンテナ（D-04、structure.md 2章・3章）。
# 統括スクリプトが `docker compose run --rm -T worker <段階> …` で起動する。
# 設定（config/）と実行データ（${TR_DATA_DIR}）はイメージに入れず、compose.yaml でマウントする。
# ビルドの前に bin/setup-third-party.sh で last30days-skill を置く（D-01）。
#
# ベースイメージはダイジェストで固定する（タグの付け替えで中身が変わらないように）。版を上げるときは
# タグとダイジェストを一緒に変える（docker buildx imagetools inspect <タグ> で調べる）。

FROM ghcr.io/astral-sh/uv:0.14.0@sha256:63f073253f2826c7776cfd6072c08003422c4ada0ed87c7edc734ad2358f2c7f AS uv

FROM python:3.14.11-slim@sha256:6d1ef73b35eb9aa9e2e268517bc82e2e8ec7a74dbac397b46c70b020331084d0 AS build
RUN export DEBIAN_FRONTEND=noninteractive \
    && apt-get update \
    && apt-get upgrade --yes \
    && apt-get install --yes --no-install-recommends ca-certificates \
    && update-ca-certificates --fresh \
    && rm -rf /var/lib/apt/lists/*
COPY --from=uv /uv /usr/local/bin/uv
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never \
    UV_PROJECT_ENVIRONMENT=/app/.venv \
    UV_SYSTEM_CERTS=true
WORKDIR /build
# 依存だけを先に入れ、コードの変更で依存の層を作り直さないようにする
COPY pyproject.toml uv.lock README.md ./
RUN uv sync --frozen --no-dev --no-install-project
COPY src/ src/
RUN uv sync --frozen --no-dev --no-editable

# 実行用のイメージには uv とビルドの作業場所を入れない
FROM python:3.14.11-slim@sha256:6d1ef73b35eb9aa9e2e268517bc82e2e8ec7a74dbac397b46c70b020331084d0
RUN export DEBIAN_FRONTEND=noninteractive \
    && apt-get update \
    && apt-get upgrade --yes \
    && apt-get install --yes --no-install-recommends ca-certificates \
    && update-ca-certificates --fresh \
    && rm -rf /var/lib/apt/lists/*
COPY --from=build /app/.venv /app/.venv
# last30days-skill は LICENSE と収集スクリプトだけを、同じ配置のままコピーする（D-01・D-02）
COPY third_party/last30days/LICENSE /app/third_party/last30days/LICENSE
COPY third_party/last30days/skills/last30days/scripts/ /app/third_party/last30days/skills/last30days/scripts/
ENV PATH=/app/.venv/bin:$PATH \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
WORKDIR /app
# root で動かさない。データ用フォルダに書けるよう、compose.yaml で運用者の UID・GID に上書きする
USER 65534:65534
ENTRYPOINT ["tech-researcher"]
