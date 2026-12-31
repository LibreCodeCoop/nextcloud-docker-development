#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 LibreCode coop and contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

setup() {
	CLONE="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)/.docker/scripts/clone-nextcloud.sh"
	WORKERS="$BATS_TEST_TMPDIR/.workers"
	UPSTREAM="$BATS_TEST_TMPDIR/upstream"
	mkdir -p "$WORKERS"/{.shared,a/volumes/nextcloud,b/volumes/nextcloud}

	# Small repositories take the place of the ones at GitHub.
	export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig"
	git config --global user.name Test
	git config --global user.email test@example.com
	git config --global protocol.file.allow always
	git config --global "url.file://$UPSTREAM/.insteadOf" https://github.com/nextcloud/

	git init -q "$UPSTREAM/3rdparty"
	echo library > "$UPSTREAM/3rdparty/library.php"
	git -C "$UPSTREAM/3rdparty" add .
	git -C "$UPSTREAM/3rdparty" commit -qm library

	git init -q -b stable35 "$UPSTREAM/server"
	echo first > "$UPSTREAM/server/version.php"
	git -C "$UPSTREAM/server" submodule --quiet add https://github.com/nextcloud/3rdparty 3rdparty
	git -C "$UPSTREAM/server" add .
	git -C "$UPSTREAM/server" commit -qm first
	git -C "$UPSTREAM/server" tag -a v35.0.0 -m v35.0.0
}

clone() {
	cd "$WORKERS/$1/volumes/nextcloud"
	bash "$CLONE" "$2" "${3-$WORKERS/.shared}"
}

own_objects() {
	find .git/objects .git/modules -type f \( -path '*/objects/??/*' -o -name '*.pack' \)
}

@test "workers share Git objects and have their own files" {
	clone a stable35
	[ -z "$(own_objects)" ]
	echo changed > version.php

	clone b stable35
	[ -z "$(own_objects)" ]
	[ "$(cat version.php)" = first ]
	[ "$(cat 3rdparty/library.php)" = library ]
	[ -z "$(git status --porcelain)" ]
	[ "$(git rev-parse --abbrev-ref '@{upstream}')" = origin/stable35 ]
}

@test "a new worker gets the newest commit and the old one keeps working" {
	clone a stable35
	echo second > "$UPSTREAM/server/version.php"
	git -C "$UPSTREAM/server" commit -qam second

	clone b stable35
	[ "$(cat version.php)" = second ]

	cd "$WORKERS/a/volumes/nextcloud"
	[ "$(git show HEAD:version.php)" = first ]
	git pull -q
	[ "$(cat version.php)" = second ]
}

@test "the clone works when its directories are mounted in another place" {
	clone a stable35
	mv "$WORKERS" "$BATS_TEST_TMPDIR/moved"
	cd "$BATS_TEST_TMPDIR/moved/a/volumes/nextcloud"
	[ "$(git show HEAD:version.php)" = first ]
	[ "$(git -C 3rdparty show HEAD:library.php)" = library ]
}

@test "a failed branch lookup is not taken for a tag" {
	mkdir "$BATS_TEST_TMPDIR/bin"
	REAL_GIT="$(command -v git)"
	export REAL_GIT
	printf '#!/bin/sh\n[ "$1" != ls-remote ] || exit 128\nexec "$REAL_GIT" "$@"\n' > "$BATS_TEST_TMPDIR/bin/git"
	chmod +x "$BATS_TEST_TMPDIR/bin/git"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"
	run clone a stable35
	[ "$status" -ne 0 ]
}

@test "a tag can be used" {
	clone a v35.0.0
	[ "$(cat version.php)" = first ]
}

@test "without a shared directory the clone is complete" {
	clone a stable35 ''
	[ -n "$(own_objects)" ]
	[ ! -e .git/objects/info/alternates ]
	[ "$(cat 3rdparty/library.php)" = library ]
	[ "$(git rev-parse --abbrev-ref '@{upstream}')" = origin/stable35 ]
}
