#!/bin/bash
# SPDX-FileCopyrightText: 2026 LibreCode coop and contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

# Clone the branch or tag $1 of Nextcloud into the current directory. When the
# directory $2 exists, the Git objects stay there and every worker shares them.

set -euo pipefail

version="$1"
shared="${2:-}"
submodule_options=()

git init --quiet
git remote add origin https://github.com/nextcloud/server

if [[ -n "$shared" && -d "$shared" ]]; then
    # Workers that start together wait for each other instead of downloading twice.
    exec 9> "$shared/lock"
    flock 9

    for name in server 3rdparty; do
        [[ -d "$shared/$name.git" ]] && continue
        git init --quiet --bare "$shared/$name.git"
        # The workers need objects that nothing in this repository points to.
        git -C "$shared/$name.git" config gc.auto 0
    done

    git -C "$shared/server.git" fetch --depth=1 https://github.com/nextcloud/server "+$version:refs/shared/$version"
    git -C "$shared/3rdparty.git" fetch https://github.com/nextcloud/3rdparty '+refs/heads/*:refs/heads/*'
    submodule_options=(--reference "$shared/3rdparty.git")

    # This relative path is right in the container and also on the host.
    echo ../../../../../.shared/server.git/objects > .git/objects/info/alternates
    cp "$shared/server.git/shallow" .git/shallow
    commit="$(git -C "$shared/server.git" rev-parse "refs/shared/$version^{commit}")"
else
    git fetch --depth=1 origin "$version"
    commit="$(git rev-parse "FETCH_HEAD^{commit}")"
fi

branch="$(git ls-remote --heads origin "refs/heads/$version")"
if [[ -n "$branch" ]]; then
    git update-ref "refs/remotes/origin/$version" "$commit"
    git checkout "$version"
else
    git checkout --detach "$commit"
fi
git submodule update --init --recursive "${submodule_options[@]}"

if [[ ${#submodule_options[@]} -gt 0 ]]; then
    echo ../../../../../../../.shared/3rdparty.git/objects > .git/modules/3rdparty/objects/info/alternates
fi
