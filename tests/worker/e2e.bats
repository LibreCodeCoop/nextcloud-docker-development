#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 LibreCode coop and contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

setup() {
	REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
	E2E="$REPO_ROOT/.docker/bin/test-e2e"

	# Stub that records what the script asks Docker for.
	export DOCKER_LOG="$BATS_TEST_TMPDIR/docker.log"
	mkdir -p "$BATS_TEST_TMPDIR/bin"
	cat > "$BATS_TEST_TMPDIR/bin/docker" <<-'STUB'
		#!/bin/sh
		{ printf '%s ' "${COMPOSE_PROJECT_NAME:-main}"; printf '<%s>' "$@"; echo; } >> "$DOCKER_LOG"
		case "$*" in *"config --format json"*) printf '{\n  "name": "my-project",\n}\n' ;; esac
	STUB
	chmod +x "$BATS_TEST_TMPDIR/bin/docker"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"
	unset COMPOSE_PROJECT_NAME
}

@test "e2e runs the tests of any app and keeps Playwright options intact" {
	run sh "$E2E" apps-extra/my_app --grep "creates a file"
	[ "$status" -eq 0 ]
	grep -Fq '<-w></var/www/html/apps-extra/my_app><playwright><npx><playwright><test><--grep><creates a file>' "$DOCKER_LOG"
}

@test "e2e never recreates the running Nextcloud" {
	run sh "$E2E" apps-extra/my_app
	[ "$status" -eq 0 ]
	grep -Fq '<up><-d><--no-deps><playwright>' "$DOCKER_LOG"
}

@test "e2e can target a worker" {
	run env DB_TYPE=sqlite sh "$E2E" --worker alpha apps-extra/my_app
	[ "$status" -eq 0 ]
	grep -Eq '^ncdev-alpha .*<npx><playwright><test>$' "$DOCKER_LOG"
	! grep -q '^main ' "$DOCKER_LOG"
}

@test "e2e UI and report are announced at the address served by the proxy" {
	for mode in --ui --report; do
		run sh "$E2E" "$mode" apps-extra/my_app
		[ "$status" -eq 0 ]
		[[ "$output" == *"https://my-project-playwright.localhost"* ]]
	done
}

@test "e2e requires an app" {
	run sh "$E2E"
	[ "$status" -eq 2 ]
	run sh "$E2E" --ui
	[ "$status" -eq 2 ]
}

@test "Playwright runs as the owner of the app files" {
	run env HOST_UID=1234 HOST_GID=1235 "$(PATH="${PATH#*:}" command -v docker)" compose --profile playwright --file "$REPO_ROOT/docker-compose.yml" config
	[ "$status" -eq 0 ]
	[[ "$output" == *"user: 1234:1235"* ]]
}
