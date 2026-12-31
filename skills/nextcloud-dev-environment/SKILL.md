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

Pick an ID with lowercase letters, digits, `-` or `_`. Export the choices once,
because **every** `dev-worker` command needs the same values:

```bash
export NCDD_WORKSPACE=/work/issue-123
export VERSION_NEXTCLOUD=stable35   # branch of nextcloud/server, default: master
export PHP_VERSION=83
export DB_TYPE=sqlite               # sqlite, mysql, mariadb or pgsql

sh ./dev-worker issue-123 up
sh ./dev-worker issue-123 urls
```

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
- `db-exec` runs a command in the database container.

## 4. Find out what went wrong

```bash
sh ./dev-worker issue-123 status
sh ./dev-worker issue-123 logs nextcloud
sh ./dev-worker issue-123 exec tail -n 20 data/nextcloud.log
```

`logs` shows the containers. Errors of the apps are in `data/nextcloud.log`,
with one JSON object per line.

## 5. Clean up

```bash
sh ./dev-worker issue-123 destroy
```

This removes the database and data of that worker and keeps your apps. Destroy
only the workers you created: other people and agents may be using the others.

## Limits to know

- Run Git on the host. A Git worktree mounted as an app is not a repository
  inside the container.
- The first start adds `hmr_enabler`, `viewer` and `files_pdfviewer` to your
  workspace. They are not part of your change.
- Before choosing versions, check which PHP and database versions that Nextcloud
  accepts. The environment does not check it for you.

More details: [worker workspaces](../../docs/worker-workspaces.md) and
[advanced setup](../../docs/advanced-setup.md).
