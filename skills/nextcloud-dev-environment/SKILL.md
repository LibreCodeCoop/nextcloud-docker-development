---
name: nextcloud-dev-environment
description: Start an isolated Nextcloud with nextcloud-docker-development to develop, reproduce a bug or test any Nextcloud app. Use it when a task needs a running Nextcloud, with a chosen Nextcloud, PHP or database version.
---

# Nextcloud development environment

Use `dev-worker` from the root of `nextcloud-docker-development`. Each worker is
a separate Nextcloud, with its own database, data and URL. Do not write your own
Compose file and do not use the production `nextcloud` image: it has no
development tools.

## 1. Prepare the apps

Put every app the task needs in one directory. Each app folder must have the ID
of the app as its name:

```text
/work/issue-123/
├── my_app/
└── another_app/
```

## 2. Start a worker

Run `sh ./dev-worker list --json` to see the workers that already exist. Pick a
new ID with lowercase letters, digits, `-` or `_`, and give the choices to `up`:

```bash
NCDD_WORKSPACE=/work/issue-123 \
VERSION_NEXTCLOUD=stable35 \
PHP_VERSION=83 \
DB_TYPE=sqlite \
sh ./dev-worker issue-123 up

sh ./dev-worker issue-123 urls
```

- `VERSION_NEXTCLOUD` is a branch of nextcloud/server (default: `master`).
- `DB_TYPE` is `sqlite`, `mysql`, `mariadb` or `pgsql` (default: `mysql`).
- `NCDD_SETUP_DIR` is a directory with `.sh` files to run after the installation.

`up` saves the choices and the other commands reuse them. The database and the
Nextcloud version of a worker cannot change: use a new ID for another version.

`up` returns when Nextcloud answers, so no extra wait is needed. The first start
downloads Nextcloud and can take a few minutes. If it stops at the time limit on
a slow network, raise `WORKER_READY_TIMEOUT` (seconds, default: 180).

SQLite is the fastest choice. Use the database of the bug report when the
problem can depend on it. For MariaDB, `MARIADB_VERSION` selects the series.

## 3. Work with the app

Commands run as `www-data` from `/var/www/html`. The apps are in `apps-extra`:

```bash
sh ./dev-worker issue-123 exec composer install --working-dir=apps-extra/my_app
sh ./dev-worker issue-123 exec sh -c 'cd apps-extra/my_app && npm ci && npm run build'
sh ./dev-worker issue-123 exec occ app:enable my_app
```

- Log in with `admin` / `admin`.
- The HTTPS certificate is self-signed: use `curl --insecure`.
- Emails sent by Nextcloud arrive in Mailpit, at the address shown by `urls`.
- Use `exec --root` only for what needs root, such as system packages.
- To see and use the pages, connect the MCP server `sh ./dev-worker browser`
  after a worker is up. Read a page with `browser_snapshot`.
- `db-exec` runs a command in the database container.

## 4. Find out what went wrong

```bash
sh ./dev-worker issue-123 doctor
sh ./dev-worker issue-123 logs nextcloud
sh ./dev-worker issue-123 exec tail -n 20 data/nextcloud.log
```

Start with `doctor`: it shows the services, the versions, which apps are enabled
and the recent errors. It fails when Nextcloud does not answer. `logs` shows the
containers. Errors of the apps are in `data/nextcloud.log`,
with one JSON object per line.

## 5. Repeat a test from the same state

```bash
sh ./dev-worker issue-123 snapshot before-migration
sh ./dev-worker issue-123 restore before-migration
sh ./dev-worker issue-123 reset
```

`snapshot` saves the database, files and configuration, and `restore` goes back to
them. `reset` installs Nextcloud again and erases the data. None of them changes
your apps.

## 6. Clean up

```bash
sh ./dev-worker issue-123 destroy
```

This removes the database and data of that worker and keeps your apps. Destroy
only the workers you created: other people and agents may be using the others.

## Limits to know

- Git works inside the container, also for apps that are Git worktrees. Run `up`
  again after adding a worktree, and create or remove worktrees on the host.
- Before choosing versions, check which PHP and database versions that Nextcloud
  accepts. The environment does not check it for you.

More details: [worker workspaces](../../docs/worker-workspaces.md) and
[advanced setup](../../docs/advanced-setup.md).
