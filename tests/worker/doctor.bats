#!/usr/bin/env bats
# SPDX-FileCopyrightText: 2026 LibreCode coop and contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

setup() {
	DOCTOR="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)/.docker/scripts/doctor.php"

	cd "$BATS_TEST_TMPDIR"
	mkdir -p data apps-extra/my_app/appinfo apps-extra/wrong_name/appinfo
	echo '<info><id>my_app</id><version>1.2.3</version></info>' > apps-extra/my_app/appinfo/info.xml
	echo '<info><id>other_app</id><version>2.0.0</version></info>' > apps-extra/wrong_name/appinfo/info.xml
	cat > occ <<-'STUB'
		<?php
		echo $argv[1] === 'status'
			? '{"installed":true,"versionstring":"35.0.1","maintenance":false,"needsDbUpgrade":true}'
			: '{"enabled":{"my_app":"1.2.3"}}';
	STUB
	export VERSION_NEXTCLOUD=stable35 DB_TYPE=sqlite
}

log() {
	printf '{"level":%s,"time":"%s","app":"my_app","message":"%s","exception":{"File":"/app/Service.php","Line":7}}\n' "$@" >> data/nextcloud.log
}

@test "doctor shows versions and the state of each app" {
	run php "$DOCTOR"
	[ "$status" -eq 0 ]
	[[ "$output" == *"35.0.1 (stable35"* ]]
	[[ "$output" == *"occ upgrade"* ]]
	[[ "$output" == *"my_app "*"1.2.3"*"enabled"* ]]
	[[ "$output" == *"other_app "*"2.0.0"*"disabled"*'"wrong_name" to "other_app"'* ]]
}

@test "doctor does not guess the state of the apps when occ fails" {
	echo '<?php echo "broken"; exit(1);' > occ
	run php "$DOCTOR"
	[ "$status" -eq 0 ]
	[[ "$output" == *"my_app "*"unknown"* ]]
	[[ "$output" != *"disabled"* ]]
}

@test "doctor groups repeated errors and ignores the rest of the log" {
	log 0 09:00 'debug detail'
	log 3 10:00 'cannot save'
	log 3 10:05 'cannot save'
	echo 'broken line' >> data/nextcloud.log

	run php "$DOCTOR"
	[ "$status" -eq 0 ]
	[ "$(grep -c 'cannot save' <<<"$output")" -eq 1 ]
	[[ "$output" == *"10:05 (2x)"*"cannot save"*"/app/Service.php:7"* ]]
	[[ "$output" != *"debug detail"* ]]
}

@test "doctor finds the last errors of a big log" {
	log 3 08:00 'very old'
	head -c 6000000 /dev/zero | tr '\0' 'x' | fold -w 1000 >> data/nextcloud.log
	echo >> data/nextcloud.log
	log 3 11:00 'just happened'

	run php "$DOCTOR"
	[[ "$output" == *"just happened"* ]]
	[[ "$output" != *"very old"* ]]
}
