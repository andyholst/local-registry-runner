REG := localhost:5000

.PHONY: up down status prune gc smoke register-runner

up:            ## Start the local registry container
	docker compose up -d registry

down:          ## Stop the local registry container
	docker compose down

status:        ## Show registry container health
	docker inspect --format '{{.State.Status}}' registry
	curl -sf http://$(REG)/v2/ >/dev/null && echo "registry serving"

prune:         ## Delete old tags, keeping 3 versions + latest per repo (KEEP_PER_REPO=N to change)
	./scripts/prune_registry.sh

gc:            ## Reclaim disk (stops registry, garbage-collects, restarts)
	docker stop registry
	docker run --rm -v /home/asimov/registry/data:/var/lib/registry -v $(CURDIR)/config/config.yml:/etc/distribution/config.yml:ro \
		registry:2 registry garbage-collect /etc/distribution/config.yml --delete-untagged
	docker start registry

smoke:         ## Push a test image and verify it lands in the catalog
	docker pull -q alpine:latest
	docker tag alpine:latest $(REG)/smoke-test:latest
	docker push $(REG)/smoke-test:latest
	curl -sf http://$(REG)/v2/_catalog

register-runner: ## Register this box as a GitHub Actions self-hosted runner (REPO=owner/name)
	./scripts/register_runner.sh $(REPO)
