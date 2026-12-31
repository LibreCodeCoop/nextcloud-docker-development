#!/bin/bash

# Set uid of host machine
usermod --non-unique --uid "${HOST_UID}" www-data
groupmod --non-unique --gid "${HOST_GID}" www-data

# Clone Nextcloud repository, if needed
if [ ! -d ".git" ]; then
    chown -R www-data:www-data .
    runuser -u www-data -- git config --global --add safe.directory /var/www/html
    runuser -u www-data -- git init
    runuser -u www-data -- git remote add origin https://github.com/nextcloud/server
    runuser -u www-data -- git fetch --depth=1 origin "${VERSION_NEXTCLOUD}"
    runuser -u www-data -- git checkout "${VERSION_NEXTCLOUD}"
    runuser -u www-data -- git submodule update --init --recursive
fi

install -d -o www-data -g www-data \
    data \
    apps-writable \
    config \
    apps-extra

db_type="${DB_TYPE:-${DB_HOST:-mysql}}"
db_host="${DB_HOST:-$db_type}"
db_driver="${DB_DRIVER:-$db_type}"

export DB_TYPE="$db_type"
export DB_HOST="$db_host"
export DB_DRIVER="$db_driver"

# Wait for database
php /var/www/scripts/wait-for-db.php

install_cmd_status=0

# An empty or incomplete config.php (interrupted install) must not block a new installation
if [[ -f "config/config.php" ]] && ! grep -qE "'installed'[[:space:]]*=>[[:space:]]*true" config/config.php; then
    echo "⚠️  Found an empty or incomplete config/config.php. Removing it to install from scratch."
    rm -f config/config.php
fi

# Set configurations, if needed
if [[ ! -f "config/config.php" && ${AUTOINSTALL} -eq 1 ]]; then
    echo "⌛️ Starting installation ..."
    if [[ "${db_type}" == 'mysql' || "${db_type}" == 'mariadb' ]]; then
        occ maintenance:install --verbose --database="${db_driver}" --database-name="${MYSQL_DATABASE}" --database-host="${db_host}" --database-port= --database-user="${MYSQL_USER}" --database-pass="${MYSQL_PASSWORD}" --admin-user="${NEXTCLOUD_ADMIN_USER}" --admin-pass="${NEXTCLOUD_ADMIN_PASSWORD}" --admin-email="${NEXTCLOUD_ADMIN_EMAIL}"
        install_cmd_status=$?
    elif [[ "${db_type}" == 'pgsql' ]]; then
        occ maintenance:install --verbose --database="${db_driver}" --database-name="${POSTGRES_DB}" --database-host="${db_host}" --database-port= --database-user="${POSTGRES_USER}" --database-pass="${POSTGRES_PASSWORD}" --admin-user="${NEXTCLOUD_ADMIN_USER}" --admin-pass="${NEXTCLOUD_ADMIN_PASSWORD}" --admin-email="${NEXTCLOUD_ADMIN_EMAIL}"
        install_cmd_status=$?
    elif [[ "${db_type}" == 'sqlite' ]]; then
        occ maintenance:install --verbose --database="sqlite" --admin-user="${NEXTCLOUD_ADMIN_USER}" --admin-pass="${NEXTCLOUD_ADMIN_PASSWORD}" --admin-email="${NEXTCLOUD_ADMIN_EMAIL}"
        install_cmd_status=$?
    else
        occ maintenance:install --verbose --database="${db_driver}" --admin-user="${NEXTCLOUD_ADMIN_USER}" --admin-pass="${NEXTCLOUD_ADMIN_PASSWORD}" --admin-email="${NEXTCLOUD_ADMIN_EMAIL}"
        install_cmd_status=$?
    fi

    if [[ ${install_cmd_status} -ne 0 ]]; then
        db_reset_hint="volumes/nextcloud/config and volumes/nextcloud/data"
        if [[ "${db_type}" == 'mysql' ]]; then
            db_reset_hint="volumes/mysql/data, ${db_reset_hint}"
        elif [[ "${db_type}" == 'mariadb' ]]; then
            db_reset_hint="volumes/mariadb/data, ${db_reset_hint}"
        elif [[ "${db_type}" == 'pgsql' ]]; then
            db_reset_hint="volumes/postgres/data, ${db_reset_hint}"
        fi

        echo "❌ Installation failed. Check the logs above for the exact reason."
        echo "   If this is a local reset issue, remove: ${db_reset_hint}"
        exit ${install_cmd_status}
    fi

    echo "🔧 Making initial config ..."
    occ config:import <<EOF
{
    "system": {
        "apps_paths":[
            {
                "path":"/var/www/html/apps",
                "url":"/apps",
                "writable":false
            },
            {
                "path":"/var/www/html/apps-extra",
                "url":"/apps-extra",
                "writable":false
            },
            {
                "path":"/var/www/html/apps-writable",
                "url":"/apps-writable",
                "writable":true
            }
        ]
    }
}
EOF

    occ config:system:set memcache.local             --value "\OC\Memcache\APCu"
    occ config:system:set memcache.distributed       --value "\OC\Memcache\Redis"
    occ config:system:set redis host                 --value "redis"

    occ config:system:set debug                      --value true --type boolean
    occ config:system:set loglevel                   --value 0 --type integer
    occ config:system:set query_log_file             --value /var/www/html/data/database.log

    occ config:system:set default_phone_region       --value "${DEFAULT_PHONE_REGION}"
    occ config:system:set allow_local_remote_servers --value true --type boolean

    occ config:system:set mail_from_address          --value "${MAIL_FROM_ADDRESS}"
    occ config:system:set mail_domain                --value "${MAIL_DOMAIN}"
    occ config:system:set mail_smtpport              --value "${MAIL_SMTPPORT}" --type integer
    occ config:system:set mail_smtphost              --value "${MAIL_SMTPHOST}"

    occ config:app:set core backgroundjobs_mode      --value "cron"

    occ config:system:set auth.bruteforce.protection.enabled --value false --type boolean

    # Extra apps stay out of apps-extra, which holds only the apps of the developer
    for app in ${NCDD_APPS}; do
        case "${app}" in
            *://*) app_url="${app}" ;;
            *) app_url="https://github.com/nextcloud/${app}" ;;
        esac
        app_id="$(basename "${app_url}" .git)"

        if [[ -d "apps/${app_id}" || -d "apps-extra/${app_id}" ]]; then
            echo "ℹ️  App ${app_id} is already available. Skipping."
            continue
        fi

        # Use the branch of this Nextcloud version. Apps without it support many
        # versions in their default branch.
        app_branch=()
        if git ls-remote --exit-code --heads "${app_url}" "refs/heads/${VERSION_NEXTCLOUD}" > /dev/null; then
            app_branch=(--branch "${VERSION_NEXTCLOUD}")
        fi

        echo "⌛️ Installing app ${app_id} ..."
        if ! runuser -u www-data -- git clone --depth 1 "${app_branch[@]}" "${app_url}" "apps-writable/${app_id}" ||
            ! occ app:enable "${app_id}"; then
            echo "⚠️  Could not install app ${app_id}. See the messages above."
        fi
    done

    for user in ${NCDD_USERS}; do
        echo "👤 Creating user ${user} ..."
        OC_PASS="${user}" occ user:add --password-from-env "${user}" ||
            echo "⚠️  Could not create user ${user}. See the message above."
    done

    for script in /var/www/setup.d/*.sh; do
        [[ -f "${script}" ]] || continue
        echo "⌛️ Running $(basename "${script}") ..."
        runuser -u www-data -- env HOME=/var/www bash "${script}" ||
            echo "⚠️  $(basename "${script}") failed. See the messages above."
    done

    echo "🥳 Setup completed !!!"
fi

if ! occ status | grep -q 'installed: true'; then
    echo "❌ Nextcloud is not installed. Skipping startup tasks and stopping container."
    exit 1
fi

if [[ -n "${NEXTCLOUD_HOST:-}" ]]; then
    nextcloud_protocol="${NEXTCLOUD_PROTOCOL:-https}"
    case "${nextcloud_protocol}" in
        http|https) ;;
        *)
            echo "❌ Unsupported NEXTCLOUD_PROTOCOL: ${nextcloud_protocol}" >&2
            exit 1
            ;;
    esac

    echo "🔧 Setting canonical Nextcloud URL to ${nextcloud_protocol}://${NEXTCLOUD_HOST} ..."
    occ config:system:set trusted_domains 1 --value "${NEXTCLOUD_HOST}"
    occ config:system:set overwritehost --value "${NEXTCLOUD_HOST}"
    occ config:system:set overwriteprotocol --value "${nextcloud_protocol}"
fi

# Run cron
echo "📅 Running cron for the first time ..."
exec busybox crond -f -l 0 -L /dev/stdout > /dev/null 2>&1 &
runuser -u www-data -- php -f /var/www/html/cron.php

# Start PHP-FPM
echo "Starting PHP-FPM..."
exec "$@"
