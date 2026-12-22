SHELL := /bin/sh

GO_VERSION      := 1.27.5
BUF_VERSION     := 1.76.0
FLUTTER_VERSION := 3.50.3

FLUTTER ?= $(shell command -v flutter 2>/dev/null || echo $(HOME)/development/flutter/bin/flutter)
DART    ?= $(dir $(FLUTTER))dart
export DART

VERSION ?= $(shell git describe --tags --always --dirty 2>/dev/null || echo dev)
LDFLAGS := -s -w -X main.version=$(VERSION)
GOTOOLS := go tool -modfile=tools/go.mod

BIN      := bin
DIST     := internal/web/dist
GEN_DIRS := gen client/lib/proto
PROTOS   := $(shell find proto -name '*.proto' 2>/dev/null)

FLUTTER_BUILD_FLAGS := --wasm --web-content-hash --no-web-resources-cdn --release

.PHONY: all doctor tools gen check-gen golden gen-sql check-sql skin-schemas cue-sounds client client-visual visual visual-chromium visual-webkit visual-update embed build build-go cross run smoke \
	docker docker-multi docker-smoke \
	test test-go test-timing test-navidrome soak soak-spotify soak-spotify-smoke kookbot soak-bots soak-bots-long test-client lint lint-go lint-proto lint-client lint-ci secrets clean namesvc-deploy

.NOTPARALLEL:

all: build

doctor:
	@echo "go:      $$(go env GOVERSION) (want go$(GO_VERSION))"
	@echo "buf:     $$(buf --version) (want $(BUF_VERSION))"
	@echo "flutter: $$($(FLUTTER) --version 2>/dev/null | head -1) (want $(FLUTTER_VERSION))"
	@test "$$(go env GOVERSION)" = "go$(GO_VERSION)" || echo "WARNING: Go version differs from the pin"
	@test "$$(buf --version)" = "$(BUF_VERSION)" || echo "WARNING: buf version differs from the pin"
	@$(FLUTTER) --version 2>/dev/null | head -1 | grep -q "Flutter $(FLUTTER_VERSION) " || echo "WARNING: Flutter version differs from the pin"

tools:
	cd tools && go mod download
	cd tools/protoc_dart && "$(DART)" pub get

gen:
ifeq ($(strip $(PROTOS)),)
	@echo "no protos yet; removing any generated code"
	rm -rf $(GEN_DIRS)
else
	buf generate
	"$(DART)" format client/lib/proto
endif

check-gen: gen
	git diff --exit-code -- $(GEN_DIRS)
	@untracked=$$(git ls-files --others --exclude-standard -- $(GEN_DIRS)); \
		test -z "$$untracked" || { echo "$$untracked"; echo "generated code is untracked: run make gen and commit it"; exit 1; }

golden:
	go test ./internal/protocol -run Golden -update

SQLC_OUT := internal/store/db

gen-sql:
	rm -rf $(SQLC_OUT)
	$(GOTOOLS) sqlc generate

check-sql: gen-sql
	git diff --exit-code -- $(SQLC_OUT)
	@untracked=$$(git ls-files --others --exclude-standard -- $(SQLC_OUT)); \
		test -z "$$untracked" || { echo "$$untracked"; echo "generated code is untracked: run make gen-sql and commit it"; exit 1; }

client:
	id=$$(date -u +%Y%m%d%H%M%S) && cd client && "$(FLUTTER)" pub get && \
		"$(FLUTTER)" build web $(FLUTTER_BUILD_FLAGS) --dart-define=KOOKBOX_BUILD_ID=$$id && \
		printf '%s' "$$id" > build/web/build-id

client-visual:
	cd client && "$(FLUTTER)" pub get && "$(FLUTTER)" build web $(FLUTTER_BUILD_FLAGS) \
		-t lib/visual_main.dart -o build/web-visual

visual: client-visual
	$(MAKE) visual-chromium visual-webkit

visual-chromium:
	client/visual/run.sh

visual-webkit:
	cd client/visual && npm ci --no-audit --no-fund && npx playwright install webkit && \
		npx playwright test --project=webkit

visual-update: client-visual
	UPDATE_GOLDENS=1 $(MAKE) visual-chromium visual-webkit

embed:
	@test -f client/build/web/index.html || { echo "no client build: run make client"; exit 1; }
	find $(DIST) -mindepth 1 -maxdepth 1 ! -name .keep -exec rm -rf {} +
	cp -R client/build/web/. $(DIST)/
	go run ./internal/web/precompress $(DIST)

build:
	$(MAKE) client
	$(MAKE) embed
	$(MAKE) build-go

build-go:
	go build -trimpath -ldflags "$(LDFLAGS)" -o $(BIN)/kookbox ./cmd/kookbox

cross:
	@test -f $(DIST)/index.html || { echo "client not embedded: run make client embed"; exit 1; }
	CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags "$(LDFLAGS)" -o $(BIN)/kookbox-linux-amd64 ./cmd/kookbox
	CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -trimpath -ldflags "$(LDFLAGS)" -o $(BIN)/kookbox-linux-arm64 ./cmd/kookbox
	CGO_ENABLED=0 GOOS=darwin GOARCH=arm64 go build -trimpath -ldflags "$(LDFLAGS)" -o $(BIN)/kookbox-darwin-arm64 ./cmd/kookbox
	CGO_ENABLED=0 GOOS=darwin GOARCH=amd64 go build -trimpath -ldflags "$(LDFLAGS)" -o $(BIN)/kookbox-darwin-amd64 ./cmd/kookbox
	CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build -trimpath -ldflags "$(LDFLAGS)" -o $(BIN)/kookbox-windows-amd64.exe ./cmd/kookbox

IMAGE ?= kookbox:local
DOCKER_BUILD_ARGS := --build-arg GO_VERSION=$(GO_VERSION) --build-arg FLUTTER_VERSION=$(FLUTTER_VERSION) \
	--build-arg VERSION=$(VERSION) --build-arg REVISION=$(shell git rev-parse HEAD 2>/dev/null)

docker:
	docker buildx build --load -t $(IMAGE) $(DOCKER_BUILD_ARGS) .

docker-multi:
	docker buildx build --platform linux/amd64,linux/arm64 $(DOCKER_BUILD_ARGS) .

docker-smoke: docker
	scripts/docker-smoke.sh $(IMAGE)

run: build
	$(BIN)/kookbox

smoke: build
	scripts/smoke.sh $(BIN)/kookbox

test: test-go test-client

test-go:
	go test -race ./...
	go -C services/namesvc test -race ./...

test-timing:
	go test -count=1 -run '^(TestSkipLatency|TestSoak)$$' -v ./internal/mixer

test-navidrome:
	scripts/navidrome-it.sh

soak:
	KOOKBOX_SOAK=2h go test -count=1 -timeout=2h15m -run '^TestSoak$$' -v ./internal/mixer

# Needs the server stopped and the linked Spotify account and device to itself.
SPOTIFY_SOAK ?= 1h
soak-spotify:
	set -a; [ ! -f .env.local ] || . ./.env.local; set +a; \
	KOOKBOX_DATA="$${KOOKBOX_DATA:-$(CURDIR)/data}" KOOKBOX_SPOTIFY_SOAK=$(SPOTIFY_SOAK) \
	go test -count=1 -timeout=3h -run '^TestSpotifySoak$$' -v ./cmd/kookbox

soak-spotify-smoke:
	$(MAKE) soak-spotify SPOTIFY_SOAK=3m

SOAK_DURATION ?= 10m
SOAK_LONG_DURATION ?= 1h
SOAK_MIX ?= lemming=30,voter=10,flapper=7,skipper=2,auditor=1
SOAK_OUT ?= soak-out
export SOAK_DURATION SOAK_LONG_DURATION SOAK_MIX SOAK_OUT

kookbot:
	go build -o $(BIN)/kookbot ./cmd/kookbot

soak-bots: kookbot
	go build -race -o $(BIN)/kookbox-race ./cmd/kookbox
	scripts/soak-bots.sh $(BIN)/kookbox-race $(BIN)/kookbot -mix "$$SOAK_MIX" -duration "$$SOAK_DURATION" \
		-p99 2s -max-heap-mib 512 -advisory-resources

soak-bots-long: kookbot
	go build -o $(BIN)/kookbox ./cmd/kookbox
	scripts/soak-bots.sh $(BIN)/kookbox $(BIN)/kookbot -mix "$$SOAK_MIX" -duration "$$SOAK_LONG_DURATION" \
		-p99 1s -max-heap-mib 256 -max-heap-growth 1.5 -profile-always

skin-schemas:
	cd client && UPDATE_SKIN_SCHEMAS=1 "$(FLUTTER)" test test/skin/schema_export_test.dart

cue-sounds:
	cd client && "$(DART)" run tool/gen_cues.dart

test-client:
	cd client && "$(FLUTTER)" test

lint: lint-go lint-proto lint-client lint-ci

lint-go:
	go vet ./...
	$(GOTOOLS) golangci-lint run ./...
	go -C services/namesvc vet ./...
	go -C services/namesvc tool -modfile=$(CURDIR)/tools/go.mod golangci-lint run ./...

lint-proto:
ifeq ($(strip $(PROTOS)),)
	@echo "no protos yet; skipping buf lint"
else
	buf lint
	buf format --diff --exit-code
endif

lint-ci:
	$(GOTOOLS) actionlint

namesvc-deploy:
	services/namesvc/deploy.sh

lint-client:
	cd client && "$(FLUTTER)" analyze
	cd client && "$(DART)" format --output=none --set-exit-if-changed lib test

secrets:
	gitleaks git --redact --no-banner .
	gitleaks dir --redact --no-banner .

clean:
	rm -rf $(BIN) client/build
	find $(DIST) -mindepth 1 -maxdepth 1 ! -name .keep -exec rm -rf {} +
