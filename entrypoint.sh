#!/bin/bash

nginx_port=$WEB_PORT # Run script will set the LSA webUI port to the value of nginx_port
LSA_port=$LSA_PORT # Run script will set the LSA control port to the value of LSA_port
# $ROOT_PASSWORD Will be set as the root password/default login
# $ADD_USERS_RW List of RW users in space seperated username:password format
# $ADD_USERS_RO List of RO users in space seperated username:password format

# Web UI accounts are written to libnss-extrausers files instead of /etc, so no useradd/chpasswd:
# this works with a read-only root filesystem and with cap_drop: ALL. Rebuilt from the env on every start.
USERS_DIR=/var/lib/extrausers
NEXT_UID=2000

# $1 = password; prints a SHA-512 crypt hash with a random salt
hash_password () {
  perl -e 'print crypt($ARGV[0], $ARGV[1])' "$1" "\$6\$$(head -c 12 /dev/urandom | base64 | tr '+' '.')\$"
}

# $1 = Unparsed, individual user in username:password
# $2 = Primary group id: 0 (root) for RW, 100 (users) for RO, matching LSA's full/readonly access groups
add_user () {
  local name="${1%%:*}"
  if [[ "$1" != *:* || -z "$name" ]]; then
    echo "Skipping malformed user entry, expected username:password" >&2
    return
  fi
  echo "$name:x:$NEXT_UID:$2::/nonexistent:/usr/sbin/nologin" >> "$USERS_DIR/passwd"
  echo "$name:$(hash_password "${1#*:}")::0:99999:7:::" >> "$USERS_DIR/shadow"
  NEXT_UID=$((NEXT_UID + 1))
}

# Copies LSA files in case user mounted empty dir to server dir to svae config files
mkdir -p /opt/lsi/LSIStorageAuthority/conf/ /opt/lsi/LSIStorageAuthority/logs/

# Fail clearly instead of LSA's bare FAILED: with cap_drop: ALL, root cannot write to host folders owned by another user
for DIR in conf logs ; do
	if ! touch "/opt/lsi/LSIStorageAuthority/$DIR/.write-test" 2>/dev/null ; then
		echo "ERROR: /opt/lsi/LSIStorageAuthority/$DIR is not writable. If you use cap_drop: ALL, make the mounted host folder owned by root or add the DAC_OVERRIDE capability." >&2
		exit 1
	fi
	rm -f "/opt/lsi/LSIStorageAuthority/$DIR/.write-test"
done
cp -r --update=none /opt/lsi/backup/* /opt/lsi/LSIStorageAuthority/

mkdir -p "$USERS_DIR"
: > "$USERS_DIR/passwd"
: > "$USERS_DIR/shadow"
chmod 644 "$USERS_DIR/passwd"
chmod 600 "$USERS_DIR/shadow"

# root itself stays in /etc/passwd; its password comes from extrausers, which is searched first for shadow
if [[ -n "$ROOT_PASSWORD" ]] ; then
	echo "root:$(hash_password "$ROOT_PASSWORD")::0:99999:7:::" >> "$USERS_DIR/shadow"
fi

for USR in ${ADD_USERS_RW[@]} ; do
	add_user "$USR" 0
done

for USR in ${ADD_USERS_RO[@]} ; do
	add_user "$USR" 100
done

# exec so docker stop signals reach the service instead of a PID-1 bash that ignores them
exec /etc/init.d/LsiSASH start
