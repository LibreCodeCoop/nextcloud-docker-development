# Guide for agents

This repository is a Docker Compose environment to develop any Nextcloud app.

- **To develop or test an app with it**, follow
  [skills/nextcloud-dev-environment/SKILL.md](skills/nextcloud-dev-environment/SKILL.md).
- **To change this repository**, follow the rules below.

## Principles

- Keep it simple. Prefer the existing Compose files and `dev-worker` over a new
  script, service or dependency.
- Keep it general. The environment knows no app: no app names, app setup or
  rules of a single project. Apps own their setup.
- The shared proxy is the only HTTP entry point. Do not publish other ports for
  web services.
- Optional services use a Compose profile, so nothing extra starts by default.
- Keep the README short. Details go in `docs/`.

## Where things are

| Path | Content |
| --- | --- |
| `docker-compose.yml` | The services of an environment |
| `.docker/docker-compose.database.yml` | Database images and versions |
| `.docker/Dockerfile.php*` | One image per PHP version |
| `.docker/bin/` | Commands copied to `/usr/local/bin` in the image |
| `.docker/scripts/` | Entrypoints and the proxy coordinator |
| `dev-worker` | Isolated environments that can run side by side |
| `tests/` | Bats tests |

## Checks

Tests need [Bats](https://bats-core.readthedocs.io) and Docker Compose. These
do not start containers:

```bash
bats tests/worker
bats tests/proxy/lease.bats tests/proxy/infrastructure.bats \
	tests/proxy/services.bats tests/proxy/diagnostics.bats \
	tests/proxy/compose-policy.bats
```

CI also runs ShellCheck on `.docker/` and starts real workers. After changing
the image, build it before you start a worker, or the published image is used:

```bash
sh .docker/bin/build-nextcloud-image
```

Test behaviour, not the text of a script, and fix the cause of a failure
instead of hiding it in the test.

## Commits

Use [Conventional Commits](https://www.conventionalcommits.org) and sign off
every commit with `git commit -s`.
