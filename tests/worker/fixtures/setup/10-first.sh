#!/bin/bash
# SPDX-FileCopyrightText: 2026 LibreCode coop and contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

occ config:system:set setup_probe --value "$(id -un):$HOME:$(occ config:app:get viewer enabled)"
false
