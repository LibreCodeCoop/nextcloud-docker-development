# Nextcloud development environment

A Docker Compose-based development environment for Nextcloud.

> [!WARNING]
> This environment is intended for development only. It uses default credentials and insecure development settings and must not be used in production.

## Quick start

Start the basic environment with MySQL:

```bash
docker compose up
```

When it is ready, the terminal shows the address and the login.

For PostgreSQL, optional services, multiple environments, proxy settings,
and other advanced configuration, see the
[advanced setup guide](docs/advanced-setup.md).

## More documentation

- [Advanced setup](docs/advanced-setup.md)
- [App development](docs/apps-development.md)
- [Worker workspaces and devcontainers](docs/worker-workspaces.md)
- [FAQ](docs/faq.md)
- [Guide for agents](AGENTS.md)
