LOCALES := clashogram/locales
POT := $(LOCALES)/messages.pot
VERSION = $(shell uv run python -c 'import clashogram; print(clashogram.__version__)')
# Resolve a ruff that actually runs, in order:
#  - one already on PATH (nix develop provides it)
#  - nixpkgs via nix run: NixOS refuses to execute the binary uvx
#    downloads (dynamically linked against generic Linux)
#  - uvx everywhere else
RUFF := $(shell if command -v ruff >/dev/null 2>&1; then \
	              echo ruff; \
	            elif grep -qs "^ID=nixos" /etc/os-release && command -v nix >/dev/null 2>&1; then \
	              echo "nix run nixpkgs\#ruff --"; \
	            else \
	              echo "uvx ruff"; \
	            fi)
IMAGE ?= mehdisadeghi/clashogram
NS ?= clashogram
HOST ?= mail
CONTAINER ?= clashogram
HOST_DATA ?= /home/mx/apps/clashogramvolume
HOST_ENV ?= /home/mx/apps/clashogram/docker_env

# The live container was created without a restart policy, which is why it
# does not come back after a host reboot.
RUN_ARGS = --name $(CONTAINER) --restart=always --env-file=$(HOST_ENV) \
	   -v $(HOST_DATA):/data $(IMAGE):latest --warlog /data/warlog.db

.PHONY: help lint test verify build clean run dryrun i18n docker deploy \
	k8s k8s-deploy k8s-logs k8s-status \
	release-patch release-minor release-major release-publish

help:
	@grep -E '^[a-z0-9-]+:' Makefile | cut -d: -f1

lint:
	$(RUFF) check .

test:
	uv run --extra test pytest

verify: lint test

build:
	uv build

clean:
	rm -rf dist build *.egg-info .pytest_cache
	find . -name __pycache__ -type d -exec rm -rf {} +

# Reads COC_API_TOKEN, COC_CLAN_TAG, TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID.
run:
	uv run clashogram

dryrun:
	uv run clashogram --dryrun --loglevel DEBUG

i18n:
	uv run --extra i18n pybabel extract -k N_ -k _n:1,2 clashogram/ -o $(POT) \
		--project Clashogram --version $(VERSION)
	uv run --extra i18n pybabel update --no-fuzzy-matching -i $(POT) -d $(LOCALES)
	uv run --extra i18n pybabel compile -d $(LOCALES)

docker:
	docker build -t $(IMAGE):$(VERSION) -t $(IMAGE):latest .

deploy: docker
	docker push $(IMAGE):$(VERSION)
	docker push $(IMAGE):latest
	ssh $(HOST) 'docker pull $(IMAGE):latest && docker rm -f $(CONTAINER); docker run -d $(RUN_ARGS)'

# Each release-* target bumps clashogram/__init__.py, runs make verify,
# commits "Release vX.Y.Z" and creates the annotated tag. Verify runs
# first: a failing lint aborts before anything is touched.
release-patch:
	@scripts/release.sh patch

release-minor:
	@scripts/release.sh minor

release-major:
	@scripts/release.sh major

# Pushes the current branch and the tag matching __version__. The tag is
# what makes CI build and push the versioned multiarch images.
release-publish:
	@scripts/release.sh publish

# The namespace has to exist before anything in it, and `apply -f k8s/`
# walks the directory alphabetically, so deployment.yaml can come first.
k8s:
	kubectl apply -f k8s/namespace.yaml
	kubectl apply -f k8s/
	kubectl -n $(NS) rollout status deploy/clashogram

# Same tag every time, and imagePullPolicy only bites when a pod is
# created, so pulling a freshly built :latest needs the restart.
k8s-deploy: k8s
	kubectl -n $(NS) rollout restart deploy/clashogram
	kubectl -n $(NS) rollout status deploy/clashogram
	@$(MAKE) --no-print-directory k8s-status

k8s-logs:
	kubectl -n $(NS) logs -f deploy/clashogram

# TAG is what the manifest asks for and stays :latest whatever happens.
# RUNNING is the digest actually pulled, which is the only way to tell
# which build is live.
k8s-status:
	@kubectl -n $(NS) get pods -o custom-columns=\
	'POD:.metadata.name,READY:.status.containerStatuses[0].ready,\
	RESTARTS:.status.containerStatuses[0].restartCount,\
	TAG:.spec.containers[0].image,\
	RUNNING:.status.containerStatuses[0].imageID'
