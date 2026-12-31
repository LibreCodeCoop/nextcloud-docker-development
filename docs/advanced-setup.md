# Advanced setup

## Environment variables

The development environment can be customized through environment variables.

An `.env` file is optional. Variables can also be provided inline:

```bash
VERSION_NEXTCLOUD=stable33 docker compose up
```

By default, `VERSION_NEXTCLOUD` uses `master`. To use another Nextcloud version, set it to the corresponding branch from the [Nextcloud server repository](https://github.com/nextcloud/server).

### PHP versions

PHP 8.3 (`PHP_VERSION=83`) is the default, and PHP 8.2 (`PHP_VERSION=82`)
remains available for compatibility. PHP 8.1 is no longer supported or built;
its Dockerfile is retained in Git history only.

Base images are pinned to a PHP patch version and OCI digest. Dependabot can
update patches and digests within each supported PHP minor series. A new PHP
minor version requires an explicit Dockerfile and publishing-matrix change.

Xdebug is installed but off, because it slows every request down. Change its
mode while the environment is running:

```bash
docker compose exec nextcloud xdebug on             # step debugging
docker compose exec nextcloud xdebug develop,debug  # any Xdebug mode
docker compose exec nextcloud xdebug off
docker compose exec nextcloud xdebug                # show the current mode
```

In a worker, use `sh ./dev-worker <worker-id> exec --root xdebug on`. The choice
is kept until you change it.

To use a mode in a single command, such as test coverage, set `XDEBUG_MODE`:

```bash
docker compose exec -u www-data -e XDEBUG_MODE=coverage nextcloud <command>
```

`XDEBUG_MODE` can also be set before `docker compose up`. It then has priority
over the `xdebug` command.

## Database

MySQL is used by default:

```bash
docker compose up
```

Use `DB_TYPE` to select the database backend and keep `DB_HOST` for the
connection hostname.

The currently implemented backends are:

- `sqlite`
- `mysql` (default)
- `mariadb`
- `pgsql`

To use PostgreSQL:

```bash
DB_TYPE=pgsql docker compose up
```

Existing callers that use `DB_HOST=pgsql docker compose up` remain supported
for compatibility. New automation should use `DB_TYPE`.

### Isolated workers

The `dev-worker` helper gives automation a deterministic Compose project and
mutable data directory per worker:

```bash
sh ./dev-worker test-a up
sh ./dev-worker test-a exec occ status
sh ./dev-worker test-a logs
sh ./dev-worker test-a destroy
```

Select the existing PHP and Nextcloud dimensions in the same invocation:

```bash
PHP_VERSION=83 VERSION_NEXTCLOUD=stable35 DB_TYPE=pgsql \
  sh ./dev-worker test-pg up
```

Each worker stores mutable state under `.workers/<worker-id>/volumes` and uses
its own Compose project name. Destroying one worker removes only that worker's
Compose resources and mutable directory.

SQLite workers do not start a network database container. Their database file
lives inside the worker's isolated Nextcloud filesystem:

```bash
DB_TYPE=sqlite sh ./dev-worker sqlite-a up
DB_TYPE=sqlite sh ./dev-worker sqlite-a status
DB_TYPE=sqlite sh ./dev-worker sqlite-a destroy
```

MariaDB workers support the 10.6 and 10.11 series without editing Compose YAML:

```bash
DB_TYPE=mariadb MARIADB_VERSION=10.6 sh ./dev-worker maria106 up
DB_TYPE=mariadb MARIADB_VERSION=10.11 sh ./dev-worker maria1011 up
```

The worker maps each supported series to a pinned image. Use `DB_SQL_MODE` to
request a deterministic global SQL mode when a test suite needs one:

```bash
DB_TYPE=mariadb MARIADB_VERSION=10.11 DB_SQL_MODE=ONLY_FULL_GROUP_BY \
  sh ./dev-worker maria-full-group-by up
```

## Optional services

Optional services are enabled with Docker Compose profiles:

```bash
docker compose --profile eurooffice up
docker compose --profile playwright up
docker compose --profile signal up
docker compose --profile whatsapp up
```

Multiple profiles can be enabled together:

```bash
docker compose \
	--profile eurooffice \
	--profile playwright \
	up
```

## End-to-end tests

Run the Playwright tests of any app in the Playwright container:

```bash
sh .docker/bin/test-e2e apps-extra/my_app
sh .docker/bin/test-e2e --ui apps-extra/my_app       # interactive UI
sh .docker/bin/test-e2e --report apps-extra/my_app   # last HTML report
```

Add `--worker <worker-id>` to test in a worker. Other options go to Playwright,
such as `--grep "creates a file"`. The UI and the report open in your browser at
`https://<compose-project>-playwright.localhost`.

## Public Nextcloud URL

By default, each environment is available through the shared proxy at
`https://<compose-project>.localhost`.

Remote development platforms may expose the proxy through a different public
hostname. Set `NEXTCLOUD_HOST` and, when needed, `NEXTCLOUD_PROTOCOL` so the
proxy routing and Nextcloud canonical URL stay consistent:

```bash
NEXTCLOUD_HOST=example.dev NEXTCLOUD_PROTOCOL=https docker compose up
```

These values configure the routed host, Nextcloud `trusted_domains`,
`overwritehost`, `overwriteprotocol`, diagnostics and the default Playwright
base URL.

For remote platforms, forward the shared proxy's HTTPS port and set the public
hostname to the hostname assigned by that platform. The proxy remains the only
HTTP entry point; individual workers do not publish their nginx service on
separate host ports.

## Multiple environments

Multiple checkouts can run at the same time. Each checkout keeps its own Compose network, while the shared development proxy connects to the active project networks.

Start each environment from its own directory:

```bash
cd /path/to/first-checkout
docker compose up
```

```bash
cd /path/to/second-checkout
docker compose up
```

The Compose project name is used to build the local hostnames. With project names `first-checkout` and `second-checkout`, Nextcloud is available at:

```text
https://first-checkout.localhost
https://second-checkout.localhost
```

Open `https://localhost` to see the active environments and their available service URLs.

If the directory name creates a long local hostname, use a shorter Compose project name without renaming the directory:

```bash
COMPOSE_PROJECT_NAME=dev docker compose up
```

The shared proxy owns host ports `80` and `443` and binds to `127.0.0.1` by default. To expose the proxy on other network interfaces, set:

```bash
PROXY_IP_BIND=0.0.0.0 docker compose up
```

The proxy routes requests by the `Host` header, so this exposes every routed service of every active environment, not only Nextcloud: the environment dashboard at `localhost`, Mailpit with all captured email, and the Euro-Office, Playwright and Signal gateway services when their profiles are enabled. Mailpit, Playwright and the Signal gateway have no authentication, Euro-Office uses a default `JWT_SECRET`, and the Nextcloud admin password defaults to `admin` unless `NEXTCLOUD_ADMIN_PASSWORD` is set. Forwarding the proxy port on a remote platform has the same effect.

MySQL and PostgreSQL use independent bind settings and also default to `127.0.0.1`:

```bash
MYSQL_IP_BIND=0.0.0.0 docker compose up
POSTGRES_IP_BIND=0.0.0.0 DB_HOST=pgsql docker compose up
```

Expose development services only on trusted networks and with an appropriate host firewall.

## Docker daemon access

The proxy coordinator, reverse proxy, and certificate companion access the Docker daemon as part of the development workflow. This is an intentional trust boundary: code running through these infrastructure components can interact with the local Docker daemon.

Application containers do not receive the Docker socket. Use this development environment only with repository code you trust.

## PHP custom settings

Custom PHP settings can be added as `.ini` files in `volumes/php/`. This directory is ignored by Git and is mounted into the PHP container without replacing the default configuration bundled in the image.

For example, create `volumes/php/99-local.ini`:

```ini
memory_limit=1024M
upload_max_filesize=512M
```

Restart the PHP service after changing these files:

```bash
docker compose restart nextcloud
```

⬅️ [Back to index](../README.md)
