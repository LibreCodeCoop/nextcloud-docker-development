<?php

// SPDX-FileCopyrightText: 2026 LibreCode coop and contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

// Summary of a running Nextcloud, sent by "dev-worker doctor" to PHP in the
// container. The current directory is the root of Nextcloud.

function section(string $title): void {
	echo "\n== $title ==\n";
}

// Returns null when the command fails.
function occ(string $arguments): ?array {
	exec("php occ $arguments --output=json 2>/dev/null", $output);
	return json_decode(implode('', $output), true);
}

function git(string $arguments): string {
	return trim((string)shell_exec("git $arguments 2>/dev/null"));
}

section('Versions');
$status = occ('status');
printf("%-10s %s (%s, commit %s)\n", 'Nextcloud', $status['versionstring'] ?? 'unknown version',
	getenv('VERSION_NEXTCLOUD'), git('rev-parse --short HEAD') ?: 'unknown');
printf("%-10s %s\n", 'PHP', PHP_VERSION);
printf("%-10s %s\n", 'Database', getenv('DB_TYPE'));
foreach (['maintenance' => 'Maintenance mode is on.', 'needsDbUpgrade' => 'Nextcloud needs "occ upgrade".'] as $key => $warning) {
	if ($status[$key] ?? false) {
		echo "⚠️  $warning\n";
	}
}

if ($status === null) {
	echo "⚠️  \"occ status\" failed. Run it to see the reason.\n";
}

section('Apps in apps-extra');
$enabled = occ('app:list --enabled')['enabled'] ?? null;
$infoFiles = glob('apps-extra/*/appinfo/info.xml');
foreach ($infoFiles as $infoFile) {
	$directory = basename(dirname($infoFile, 2));
	$info = @simplexml_load_file($infoFile);
	if ($info === false) {
		printf("%-24s appinfo/info.xml is not valid XML\n", $directory);
		continue;
	}
	$id = (string)$info->id;
	$state = $enabled === null ? 'unknown' : (isset($enabled[$id]) ? 'enabled' : 'disabled');
	printf("%-24s %-14s %s%s\n", $id, $info->version, $state,
		$id === $directory ? '' : " (rename the directory \"$directory\" to \"$id\")");
}
if ($infoFiles === []) {
	echo "none\n";
}

section('Recent errors in data/nextcloud.log');
$maximumBytes = 5 * 1024 * 1024;
$log = @fopen('data/nextcloud.log', 'r');
$errors = [];
if ($log !== false) {
	if (fstat($log)['size'] > $maximumBytes) {
		fseek($log, -$maximumBytes, SEEK_END);
		fgets($log);
	}
	while (($line = fgets($log)) !== false) {
		$entry = json_decode($line, true);
		if (($entry['level'] ?? 0) < 3) {
			continue;
		}
		$exception = $entry['exception'] ?? [];
		$key = $entry['app'] . ': ' . $entry['message'];
		$count = ($errors[$key]['count'] ?? 0) + 1;
		// The most recent errors stay at the end of the list.
		unset($errors[$key]);
		$errors[$key] = [
			'count' => $count,
			'time' => $entry['time'],
			'place' => isset($exception['File']) ? $exception['File'] . ':' . $exception['Line'] : '',
		];
	}
}
foreach (array_slice($errors, -10, null, true) as $message => $error) {
	echo "{$error['time']} ({$error['count']}x) " . mb_strimwidth(strtok($message, "\n"), 0, 300, '…') . "\n";
	if ($error['place'] !== '') {
		echo "    {$error['place']}\n";
	}
}
if ($errors === []) {
	echo "none\n";
}
