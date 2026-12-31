# Worker workspaces and devcontainers

The base Docker Compose topology in this repository is the canonical Nextcloud
development runtime. A worker may optionally attach one external workspace
containing all applications needed by that environment.

This keeps the contract intentionally small: NCDD owns the runtime and the
caller owns the source directory.

## Workspace contract

A workspace is a normal host directory whose direct children are Nextcloud
application checkouts:

```text
/work/issue-123/
├── app_a/
├── app_b/
└── app_c/
```

Start a worker with:

```bash
NCDD_WORKSPACE=/work/issue-123 \
DB_TYPE=sqlite \
sh ./dev-worker issue-123 up
```

NCDD mounts that directory as:

```text
/var/www/html/apps-extra
```

The workspace can contain zero, one or many applications. NCDD does not know
which application is primary, how repositories were created, or which
application an agent intends to modify.

Without `NCDD_WORKSPACE`, the existing local
`volumes/nextcloud/apps-extra` behavior is unchanged.

## Git worktrees

An app can be a Git worktree. `up` also mounts the repository that owns it, at
the same path as on the host, so Git works inside the container too:

```bash
git -C /work/my_app worktree add /work/issue-123/my_app -b issue-123
NCDD_WORKSPACE=/work/issue-123 sh ./dev-worker issue-123 up
sh ./dev-worker issue-123 exec git -C apps-extra/my_app status
```

Run `up` again after adding a worktree to a running worker. Create and remove
worktrees on the host, because the container does not see all of them.

## Runtime dimensions

The workspace reuses the same worker dimensions as the base environment:

- `PHP_VERSION`
- `VERSION_NEXTCLOUD`
- `DB_TYPE`
- `MARIADB_VERSION` where applicable
- `DB_SQL_MODE` where applicable

For example:

```bash
NCDD_WORKSPACE=/work/pr-123 \
PHP_VERSION=83 \
VERSION_NEXTCLOUD=stable35 \
DB_TYPE=mariadb \
sh ./dev-worker pr-123 up
```

## Saved choices

`up` saves the choices of the worker in `.workers/<worker-id>/config.env`. The
other commands use the saved values, so they need no variables:

```bash
sh ./dev-worker pr-123 status
sh ./dev-worker pr-123 shell
```

They also ignore variables that are set for another worker. To change a choice,
run `up` again with the new value, for example `PHP_VERSION=82`. The database
and the Nextcloud version cannot change, because the data of the worker depends
on them: use another worker ID for that.

List the workers of this checkout, with `--json` for scripts and agents:

```bash
sh ./dev-worker list
sh ./dev-worker list --json
```

## Application setup

Dependency installation, builds and app enablement belong to the caller rather
than the NCDD lifecycle:

```bash
sh ./dev-worker pr-123 exec sh -lc \
  'cd /var/www/html/apps-extra/app_a && composer install'
```

`up` returns only when Nextcloud answers HTTP requests, so the next command can
use it right away.

`exec` and `shell` run as `www-data`, the user that owns the Nextcloud files.
For tasks that need root, such as installing system packages, add `--root`:

```bash
sh ./dev-worker pr-123 exec --root apt-get update
```

This lets agents create whatever set of app worktrees a task requires without
expanding the NCDD API for individual applications.

## When something is wrong

`doctor` shows in one place the services, the versions of Nextcloud and PHP, the
apps of the workspace and the recent errors of `data/nextcloud.log`. Repeated
errors appear once, with a counter:

```bash
sh ./dev-worker pr-123 doctor
```

It fails when Nextcloud does not answer HTTP requests, so scripts can use it as a
check.

## A browser for agents

`browser` is an [MCP server](https://github.com/microsoft/playwright-mcp) that lets
an agent open pages, click, type and see the screen. Add it to the agent:

```json
{
  "mcpServers": {
    "nextcloud-browser": {
      "command": "sh",
      "args": ["/path/to/nextcloud-docker-development/dev-worker", "browser"]
    }
  }
}
```

It opens the addresses that `urls` prints, of any worker, and accepts their
self-signed certificates. Each session starts without cookies. Start a worker
before the agent connects, because the browser uses the network of the proxy.
Without `dev-worker`, the command is `docker compose run --rm -T browser`.

## Go back to a known state

`reset` installs Nextcloud again without downloading the server, so it is much
faster than a new worker. It installs the extra apps and runs the setup scripts
again:

```bash
sh ./dev-worker pr-123 reset
```

`snapshot` saves the database, the files of the users, the configuration and the
extra apps. `restore` goes back to that point:

```bash
sh ./dev-worker pr-123 snapshot before-migration
sh ./dev-worker pr-123 restore before-migration
sh ./dev-worker pr-123 snapshot   # list the snapshots
```

These commands stop the services for a moment. They never change your apps nor
the server source. Snapshots are the files `.workers/<worker-id>/snapshots/*.tar`:
delete the ones you do not need. `destroy` removes them too.

## Isolation and cleanup

Each worker owns its Compose project name and mutable state under
`.workers/<worker-id>`. The workspace is external source state and is never
removed by `dev-worker destroy`.

The workers of a checkout share the Git objects of Nextcloud, in
`.workers/.shared`. Only the first worker of each version downloads the server,
and each one has its own files, which you can change. Do not delete that directory
while a worker exists.

Workers can therefore run in parallel with different PHP, Nextcloud and
database dimensions and with completely different application directories.

## Devcontainers

A downstream devcontainer should use the same worker contract instead of
carrying a second Compose topology. The application repository or agent can
prepare a workspace, start the worker and then execute development commands in
the `nextcloud` service.

The worker id is an isolation namespace for development convenience, not a
security boundary between untrusted workloads sharing the same Docker daemon.
