# Start development of apps

Nextcloud applications can be developed directly under
`volumes/nextcloud/apps-extra`. That directory may contain one application or
dozens of applications required by the development environment.

For isolated workers, an external directory can be used as the worker workspace.
The workspace is mounted as the complete `/var/www/html/apps-extra` directory,
so NCDD does not need to know which applications it contains.

## Local apps-extra workflow

Clone or create applications under:

```text
volumes/nextcloud/apps-extra/
```

Then use the `nextcloud` container to install dependencies or run development
commands:

```bash
docker compose exec -u www-data nextcloud bash
cd apps-extra/my_app
composer install
npm ci
```

## Extra apps

The first start also installs `hmr_enabler`, `viewer` and `files_pdfviewer`.
They go to `apps-writable`, so `apps-extra` has only your apps. Set `NCDD_APPS`
to choose others, by the name of a repository of Nextcloud or by Git URL:

```bash
NCDD_APPS="viewer notifications https://github.com/example/my_dependency" docker compose up
NCDD_APPS= docker compose up   # none
```

Each app comes from the branch of the chosen Nextcloud version, or from its
default branch when that branch does not exist. The last part of the URL must be
the app ID. Apps that need a build step belong in `apps-extra`, where you control
it. An app that is already in the server or in `apps-extra` is not installed.

## Test users and setup scripts

The first start can also create users and run your own scripts, so every new
environment begins the way you need:

```bash
NCDD_USERS="alice bob" docker compose up
```

The password of each user is the user name.

Put scripts in `.docker/setup.d`, which Git ignores, or choose another directory
with `NCDD_SETUP_DIR`. For example, `.docker/setup.d/10-my-app.sh`:

```bash
set -e
occ app:enable my_app
occ config:app:set my_app some_option --value=1
```

Files ending in `.sh` run in alphabetical order, as `www-data`, from
`/var/www/html`. They run once, after the installation, the extra apps and the
users. A script that fails does not stop the environment: the reason is in
`docker compose logs nextcloud`. `dev-worker` accepts the same variables.

## Worker workspace

A workspace is simply a directory containing the applications needed by that
worker:

```text
/tmp/workspaces/issue-123/
├── app_a/
├── app_b/
└── any_other_app/
```

Start an isolated worker with that directory:

```bash
NCDD_WORKSPACE=/tmp/workspaces/issue-123 \
DB_TYPE=sqlite \
sh ./dev-worker issue-123 up
```

`up` saves these choices, so the next commands need only the worker ID.

The complete workspace is mounted at:

```text
/var/www/html/apps-extra
```

NCDD does not assign a primary application, manage application repositories or
limit how many applications the workspace contains. Clones, Git worktrees and
other source layouts are the responsibility of the caller.

For an interactive development shell, use the worker command that keeps TTY
allocation enabled:

```bash
sh ./dev-worker issue-123 shell
```

Set `NCDD_SHELL` if a shell other than `bash` is desired.

Application-specific setup remains owned by the application repository or the
agent operating the worker. Use `exec` for non-interactive commands:

```bash
sh ./dev-worker issue-123 exec sh -lc \
  'cd /var/www/html/apps-extra/app_a && composer install'
```

Worker runtime state remains under `.workers/<worker-id>`; destroying a worker
never deletes its external workspace.

⬅️ [Back to index](../README.md)