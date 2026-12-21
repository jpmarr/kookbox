# syntax=docker/dockerfile:1.7
ARG GO_VERSION=1.27.5
ARG FLUTTER_VERSION=3.50.3
ARG DEBIAN=trixie

FROM --platform=$BUILDPLATFORM debian:${DEBIAN}-slim AS client
ARG FLUTTER_VERSION
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
 && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch "${FLUTTER_VERSION}" https://github.com/flutter/flutter.git /opt/flutter
ENV PATH=/opt/flutter/bin:$PATH FLUTTER_SUPPRESS_ANALYTICS=true CI=true
RUN flutter --disable-analytics && flutter precache --web --no-android --no-ios
WORKDIR /src/client
COPY client/pubspec.yaml client/pubspec.lock ./
RUN flutter pub get
COPY client/ ./
RUN id=$(date -u +%Y%m%d%H%M%S) \
 && flutter build web --wasm --web-content-hash --no-web-resources-cdn --release --dart-define=KOOKBOX_BUILD_ID=$id \
 && printf '%s' "$id" > build/web/build-id

FROM --platform=$BUILDPLATFORM golang:${GO_VERSION}-${DEBIAN} AS server
ARG TARGETOS TARGETARCH VERSION=dev
WORKDIR /src
COPY go.mod go.sum ./
RUN --mount=type=cache,target=/go/pkg/mod go mod download
COPY . .
COPY --from=client /src/client/build/web/ internal/web/dist/
RUN --mount=type=cache,target=/go/pkg/mod --mount=type=cache,target=/root/.cache/go-build \
    go run ./internal/web/precompress internal/web/dist \
 && CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH \
    go build -trimpath -ldflags "-s -w -X main.version=${VERSION}" -o /out/kookbox ./cmd/kookbox

FROM debian:${DEBIAN}-slim
ARG VERSION=dev REVISION=unknown
LABEL org.opencontainers.image.title="kookbox" \
      org.opencontainers.image.description="Social jukebox server" \
      org.opencontainers.image.source="https://github.com/jpmarr/kookbox" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${REVISION}"
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates ffmpeg tzdata \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --system --gid 10001 kookbox \
 && useradd --system --uid 10001 --gid kookbox --groups audio --home-dir /data --no-create-home --shell /usr/sbin/nologin kookbox \
 && install -d -o kookbox -g kookbox -m 0700 /data \
 && install -d -o kookbox -g kookbox /music
COPY --from=server /out/kookbox /usr/local/bin/kookbox
ENV KOOKBOX_ADDR=:8080 KOOKBOX_DATA=/data KOOKBOX_MUSIC=/music
EXPOSE 8080 8443
VOLUME /data
USER kookbox
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 CMD ["kookbox", "healthcheck"]
ENTRYPOINT ["kookbox"]
