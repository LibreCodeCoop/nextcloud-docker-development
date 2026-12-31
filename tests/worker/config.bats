#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 LibreCode coop and contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

setup() {
	SOURCE_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"

	# A copy keeps these workers away from the real ones.
	NCDD="$BATS_TEST_TMPDIR/ncdd"
	mkdir -p "$NCDD" "$BATS_TEST_TMPDIR/bin" "$BATS_TEST_TMPDIR/apps"
	cp -r "$SOURCE_ROOT/dev-worker" "$SOURCE_ROOT/docker-compose.yml" "$SOURCE_ROOT/.docker" "$NCDD"

	REAL_DOCKER="$(command -v docker)"
	export REAL_DOCKER
	# Containers are simulated. Only "compose config" reaches the real Docker.
	cat > "$BATS_TEST_TMPDIR/bin/docker" <<-'STUB'
		#!/bin/sh
		case "$*" in
			compose*\ config*) exec "$REAL_DOCKER" "$@" ;;
			ps*ncdev-alpha*) echo container-alpha ;;
			inspect*) printf 'state=running\nimage=example.com/nextcloud-dev-php83:latest\nVERSION_NEXTCLOUD=stable35\nDB_TYPE=sqlite\nNEXTCLOUD_HOST=ncdev-alpha.localhost\nNEXTCLOUD_PROTOCOL=https\n' ;;
		esac
	STUB
	chmod +x "$BATS_TEST_TMPDIR/bin/docker"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"
	unset COMPOSE_PROJECT_NAME DB_TYPE DB_HOST MARIADB_VERSION PHP_VERSION VERSION_NEXTCLOUD NCDD_WORKSPACE NCDD_APPS
}

worker() {
	sh "$NCDD/dev-worker" "$@"
}

@test "a worker remembers the choices made when it started" {
	NCDD_WORKSPACE="$BATS_TEST_TMPDIR/apps" NCDD_APPS='viewer text' \
		VERSION_NEXTCLOUD=stable35 PHP_VERSION=82 DB_TYPE=mariadb MARIADB_VERSION=10.6 worker alpha up

	run worker alpha config
	[ "$status" -eq 0 ]
	[[ "$output" == *"source: $BATS_TEST_TMPDIR/apps"* ]]
	[[ "$output" == *"NCDD_APPS: viewer text"* ]]
	[[ "$output" == *"VERSION_NEXTCLOUD: stable35"* ]]
	[[ "$output" == *"nextcloud-dev-php82"* ]]
	[[ "$output" == *"image: mariadb:10.6"* ]]
}

@test "variables of another worker do not reach a running worker" {
	DB_TYPE=sqlite worker alpha up
	run env DB_TYPE=pgsql PHP_VERSION=82 VERSION_NEXTCLOUD=stable34 sh "$NCDD/dev-worker" alpha config
	[ "$status" -eq 0 ]
	[[ "$output" == *"DB_TYPE: sqlite"* ]]
	[[ "$output" == *"nextcloud-dev-php83"* ]]
	[[ "$output" == *"VERSION_NEXTCLOUD: master"* ]]
}

@test "up can change the PHP version and keeps the other choices" {
	DB_TYPE=sqlite VERSION_NEXTCLOUD=stable34 worker alpha up
	PHP_VERSION=82 worker alpha up
	run worker alpha config
	[[ "$output" == *"nextcloud-dev-php82"* ]]
	[[ "$output" == *"DB_TYPE: sqlite"* ]]
	[[ "$output" == *"VERSION_NEXTCLOUD: stable34"* ]]
}

@test "up refuses to change what the data of a worker depends on" {
	DB_TYPE=sqlite worker alpha up
	run env DB_TYPE=pgsql sh "$NCDD/dev-worker" alpha up
	[ "$status" -eq 2 ]
	run env VERSION_NEXTCLOUD=stable34 sh "$NCDD/dev-worker" alpha up
	[ "$status" -eq 2 ]
	run env DB_TYPE=sqlite VERSION_NEXTCLOUD=master sh "$NCDD/dev-worker" alpha up
	[ "$status" -eq 0 ]
}

@test "a worker can be destroyed after its workspace is gone" {
	mkdir "$BATS_TEST_TMPDIR/gone"
	NCDD_WORKSPACE="$BATS_TEST_TMPDIR/gone" DB_TYPE=sqlite worker alpha up
	rmdir "$BATS_TEST_TMPDIR/gone"
	run worker alpha destroy
	[ "$status" -eq 0 ]
	[ ! -e "$NCDD/.workers/alpha" ]
}

@test "list shows every worker, with or without a container" {
	workspace="$BATS_TEST_TMPDIR/my \"apps\""
	mkdir "$workspace"
	NCDD_WORKSPACE="$workspace" DB_TYPE=sqlite worker alpha up
	DB_TYPE=sqlite worker beta up

	run worker list
	[ "$status" -eq 0 ]
	[[ "$output" == *"alpha "*"running"*"stable35"*"83"*"sqlite"*"https://ncdev-alpha.localhost"* ]]
	[[ "$output" == *"beta "*"absent"* ]]

	worker list --json > "$BATS_TEST_TMPDIR/list.json"
	[ "$(jq -r 'length' "$BATS_TEST_TMPDIR/list.json")" -eq 2 ]
	[ "$(jq -r '.[] | select(.id == "alpha") | .state' "$BATS_TEST_TMPDIR/list.json")" = running ]
	[ "$(jq -r '.[] | select(.id == "alpha") | .workspace' "$BATS_TEST_TMPDIR/list.json")" = "$workspace" ]
	[ "$(jq -r '.[] | select(.id == "alpha") | .mailpit' "$BATS_TEST_TMPDIR/list.json")" = https://ncdev-alpha-mailpit.localhost ]
}

@test "list is empty when there are no workers" {
	run worker list --json
	[ "$status" -eq 0 ]
	[ "$(printf '%s' "$output" | jq length)" -eq 0 ]
}
