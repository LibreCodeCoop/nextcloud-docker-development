#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 LibreCode coop and contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

setup() {
	SOURCE_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
	NCDD="$BATS_TEST_TMPDIR/ncdd"
	mkdir -p "$NCDD" "$BATS_TEST_TMPDIR/bin"
	cp -r "$SOURCE_ROOT/dev-worker" "$SOURCE_ROOT/docker-compose.yml" "$SOURCE_ROOT/.docker" "$NCDD"
	export NCDD DB_TYPE=mysql

	# Scripts sent to a container run here, on the directory of the worker.
	cat > "$BATS_TEST_TMPDIR/bin/docker" <<-'STUB'
		#!/bin/bash
		[[ "$*" == *" run --rm "* ]] || exit 0
		while [ "$1" != -c ]; do shift; done
		shift
		script="${1//\/worker/$NCDD/.workers/alpha}"
		shift
		exec sh -c "$script" "$@"
	STUB
	chmod +x "$BATS_TEST_TMPDIR/bin/docker"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"

	VOLUMES="$NCDD/.workers/alpha/volumes"
	worker up
	mkdir -p "$VOLUMES"/{mysql/data/.hidden,nextcloud/{config,data,apps-extra/my_app,apps-writable/viewer}}
	echo original | tee "$VOLUMES/mysql/data/.hidden/table" "$VOLUMES/nextcloud/config/config.php" \
		"$VOLUMES/nextcloud/config/config.sample.php" "$VOLUMES/nextcloud/data/file.txt" \
		"$VOLUMES/nextcloud/apps-extra/my_app/code.php" "$VOLUMES/nextcloud/version.php"
}

worker() {
	sh "$NCDD/dev-worker" alpha "$@"
}

@test "restore brings back the saved data and keeps the code" {
	worker snapshot before-test
	[ "$(worker snapshot)" = before-test ]

	echo changed | tee "$VOLUMES/mysql/data/.hidden/table" "$VOLUMES/nextcloud/config/config.php" \
		"$VOLUMES/nextcloud/data/file.txt" "$VOLUMES/nextcloud/data/new.txt" \
		"$VOLUMES/nextcloud/config/new.config.php" "$VOLUMES/nextcloud/apps-extra/my_app/code.php"
	worker restore before-test

	[ "$(cat "$VOLUMES/mysql/data/.hidden/table")" = original ]
	[ "$(cat "$VOLUMES/nextcloud/config/config.php")" = original ]
	[ "$(cat "$VOLUMES/nextcloud/data/file.txt")" = original ]
	[ ! -e "$VOLUMES/nextcloud/data/new.txt" ]
	[ ! -e "$VOLUMES/nextcloud/config/new.config.php" ]
	[ -d "$VOLUMES/nextcloud/apps-writable/viewer" ]
	[ "$(cat "$VOLUMES/nextcloud/apps-extra/my_app/code.php")" = changed ]
}

@test "reset removes the data and keeps the server, the apps and the snapshots" {
	worker snapshot saved
	worker reset

	[ -z "$(ls -A "$VOLUMES/mysql/data")" ]
	[ -z "$(ls -A "$VOLUMES/nextcloud/data")" ]
	[ -z "$(ls -A "$VOLUMES/nextcloud/apps-writable")" ]
	[ ! -e "$VOLUMES/nextcloud/config/config.php" ]
	[ -e "$VOLUMES/nextcloud/config/config.sample.php" ]
	[ -e "$VOLUMES/nextcloud/version.php" ]
	[ -e "$VOLUMES/nextcloud/apps-extra/my_app/code.php" ]
	[ "$(worker snapshot)" = saved ]
}

@test "snapshots are not replaced and their names are checked" {
	worker snapshot one
	run worker snapshot one
	[ "$status" -eq 2 ]
	run worker snapshot ../one
	[ "$status" -eq 2 ]
	run worker restore missing
	[ "$status" -eq 2 ]
	[ "$(cat "$VOLUMES/nextcloud/data/file.txt")" = original ]
}

@test "a damaged snapshot does not change the current data" {
	worker snapshot damaged
	echo 'not a tar file' > "$NCDD/.workers/alpha/snapshots/damaged.tar"
	run worker restore damaged
	[ "$status" -eq 1 ]
	[ "$(cat "$VOLUMES/mysql/data/.hidden/table")" = original ]
	[ "$(cat "$VOLUMES/nextcloud/config/config.php")" = original ]
	[ "$(cat "$VOLUMES/nextcloud/data/file.txt")" = original ]
}

@test "reset needs a worker that was started" {
	run sh "$NCDD/dev-worker" unknown reset
	[ "$status" -eq 2 ]
	[ ! -e "$NCDD/.workers/unknown" ]
}
