#!/bin/sh
# Custom entrypoint for fnOS / non-privileged Docker hosts.
#
# The 'abc' user's uid/gid is already aligned to the host user at BUILD time
# (see Dockerfile: `usermod -u 1000 abc`), so no runtime `usermod`/`chown`/
# `su-exec` is needed here — those require root capabilities fnOS may not grant.
# We simply run the app as the already-correct 'abc' user.

# Sponsorship message.
echo "
====================================================
To support this project, please consider sponsoring.
https://github.com/sponsors/mandarons
===================================================="

# Display build version if available.
if [ -f /build_version ]; then
    cat /build_version
fi

# Apply UMASK (default 022) before starting the app (matches upstream 2.5.0).
UMASK=${UMASK:-022}
case "$UMASK" in
    [0-7]|[0-7][0-7]|[0-7][0-7][0-7]|[0-7][0-7][0-7][0-7]) ;;
    *)
        echo "Invalid UMASK '$UMASK' (expected up to four octal digits, e.g. 002); using 022"
        UMASK=022
        ;;
esac
umask "$UMASK"

# Recreate runtime directories when a bind mount hides the image's
# pre-created /config (or ICLOUD_DOCKER_CONFIG_DIR) tree. We run as abc, so
# only directories owned by the aligned host user can be created here.
CONFIG_DIR="${ICLOUD_DOCKER_CONFIG_DIR:-/config}"
if ! mkdir -p /icloud "$CONFIG_DIR/session_data" /home/abc "$CONFIG_DIR/python_keyring"; then
    echo "Warning: could not create runtime directories under $CONFIG_DIR (expected writable by uid $(id -u abc):gid $(id -g abc))"
fi

# Persist python-keyring across container recreations.
export XDG_DATA_HOME="$CONFIG_DIR"

echo "Starting iCloud Docker application as uid $(id -u abc) gid $(id -g abc) (umask $(umask))..."
exec /app/init.sh
