#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 LibreCode coop and contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

setup() {
	SOURCE_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
	NCDD="$BATS_TEST_TMPDIR/ncdd"
	REPOSITORY="$BATS_TEST_TMPDIR/it's \$HOME/my_app"
	export NCDD_WORKSPACE="$BATS_TEST_TMPDIR/apps"
	export DB_TYPE=sqlite
	mkdir -p "$NCDD" "$BATS_TEST_TMPDIR/bin" "$NCDD_WORKSPACE" "$REPOSITORY"
	cp -r "$SOURCE_ROOT/dev-worker" "$SOURCE_ROOT/docker-compose.yml" "$SOURCE_ROOT/.docker" "$NCDD"

	git -C "$REPOSITORY" init -q
	git -C "$REPOSITORY" -c user.name=Test -c user.email=test@example.com \
		commit -q --allow-empty -m first

	REAL_DOCKER="$(command -v docker)"
	export REAL_DOCKER
	# Containers are simulated. Only "compose config" reaches the real Docker.
	cat > "$BATS_TEST_TMPDIR/bin/docker" <<-'STUB'
		#!/bin/sh
		case "$*" in
			compose*\ config*) exec "$REAL_DOCKER" "$@" ;;
		esac
	STUB
	chmod +x "$BATS_TEST_TMPDIR/bin/docker"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

# "compose config" prints every $ as $$.
mounted_repositories() {
	sh "$NCDD/dev-worker" alpha config --format json |
		jq -r '.services.nextcloud.volumes[] | select(.source == .target) | .target' |
		sed 's/\$\$/$/g'
}

@test "the repository of a worktree is mounted once at its own path" {
	git -C "$REPOSITORY" worktree add -q "$NCDD_WORKSPACE/my_app" -b one
	git -C "$REPOSITORY" worktree add -q "$NCDD_WORKSPACE/other_app" -b two
	sh "$NCDD/dev-worker" alpha up

	[ "$(mounted_repositories)" = "$REPOSITORY/.git" ]
}

@test "up follows the worktrees of the workspace" {
	sh "$NCDD/dev-worker" alpha up
	[ -z "$(mounted_repositories)" ]

	git -C "$REPOSITORY" worktree add -q "$NCDD_WORKSPACE/my_app" -b one
	sh "$NCDD/dev-worker" alpha up
	[ "$(mounted_repositories)" = "$REPOSITORY/.git" ]

	git -C "$REPOSITORY" worktree remove "$NCDD_WORKSPACE/my_app"
	sh "$NCDD/dev-worker" alpha up
	[ -z "$(mounted_repositories)" ]
}

@test "apps that are not worktrees add no mounts" {
	git clone -q "$REPOSITORY" "$NCDD_WORKSPACE/cloned"
	mkdir "$NCDD_WORKSPACE/plain"
	sh "$NCDD/dev-worker" alpha up
	[ -z "$(mounted_repositories)" ]
}
