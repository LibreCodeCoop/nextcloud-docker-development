#!/bin/bash
# SPDX-FileCopyrightText: 2026 LibreCode coop and contributors
# SPDX-License-Identifier: AGPL-3.0-or-later

occ config:system:set setup_order --value "$(occ config:system:get setup_probe) then second"
occ group:adduser admin alice
