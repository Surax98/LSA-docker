# Dockerized LSI Storage Authority
LSI Storage Authority (LSA) is the successor to MegaRaid Storage Manager (MSM) for managing MegaRAID cards from inside the OS. LSA improves on MSM by including a web server instead of the old MSM java client that was run locally. LSA features both local and remote server management from one interface.

## Using the Container
### Docker Run

Only pass the `--device` lines for nodes that exist on your host: `mpt2ctl` for older cards in IT mode, `mpt3ctl` for newer cards in IT mode, and `megaraid_sas_ioctl_node` for cards in RAID mode. Docker refuses to start if a listed device is missing.

```
docker run \
	--detach \
	--cap-add SYS_ADMIN \
	--volume /DataDir:/opt/lsi/LSIStorageAuthority/conf \
	--volume /LogsDir:/opt/lsi/LSIStorageAuthority/logs \
	--publish 2463:2463 \
	--publish 9000:9000 \
	--env TZ=America/New_York \
	--env ROOT_PASSWORD="password" \
	--env ADD_USERS_RW="readWriteUser:password user2:password" \
	--env ADD_USERS_RO="readOnlyUser:password" \
	--device /dev/mpt2ctl:/dev/mpt2ctl \
	--device /dev/mpt3ctl:/dev/mpt3ctl \
	--device /dev/megaraid_sas_ioctl_node:/dev/megaraid_sas_ioctl_node \
	mecjay12/lsa
```

### Docker Compose

```
services:
  lsa:
    volumes:
      - /DataDir:/opt/lsi/LSIStorageAuthority/conf
      - /LogsDir:/opt/lsi/LSIStorageAuthority/logs
    cap_add:
      - SYS_ADMIN
    ports:
      - 2463:2463
      - 9000:9000
    environment:
      - TZ=America/New_York
      - ROOT_PASSWORD=password
      - ADD_USERS_RW=readWriteUser:password user2:password
      - ADD_USERS_RO=readOnlyUser:password
    devices:
      - /dev/mpt2ctl:/dev/mpt2ctl                                   # Older devices in IT mode
      - /dev/mpt3ctl:/dev/mpt3ctl                                   # Newer devices in IT mode
      - /dev/megaraid_sas_ioctl_node:/dev/megaraid_sas_ioctl_node   # Devices in RAID mode
    image: mecjay12/lsa
```

### Running Unprivileged

`--privileged` is not needed. Pass only the device nodes of your card (see above). Cards in RAID mode also need `SYS_ADMIN`, because the `megaraid_sas` driver checks for it when the ioctl node is opened. Cards in IT mode have been reported to work with only the `--device` lines.

All other capabilities can be dropped. Web UI accounts are written to `/var/lib/extrausers` (libnss-extrausers) instead of being created with `useradd`, so no extra capabilities are needed for them:

```
    cap_drop:
      - ALL
    cap_add:
      - SYS_ADMIN
    security_opt:
      - no-new-privileges:true
```

With `cap_drop: ALL`, root inside the container can no longer write to host folders owned by another user. Either make the folders mounted on `conf` and `logs` owned by root (the default when Docker creates them), or also add `DAC_OVERRIDE` to `cap_add`. Otherwise the container stops at startup with an error naming the folder.

### Read-only Root Filesystem

The container can run with `read_only: true` if these paths get a tmpfs. LSA's files are copied from the image into `/opt/lsi/LSIStorageAuthority` on every start (about 60 MB of RAM), so that one needs `exec`:

```
    read_only: true
    tmpfs:
      - /opt/lsi/LSIStorageAuthority:exec
      - /var/lib/extrausers
      - /usr/local/var/log
```

The `conf` and `logs` volumes are mounted on top of the tmpfs as usual.

### Health Check

The image has a built-in health check that probes the web UI on `$WEB_PORT` after a 60s start period. If you override it in compose, write `$$WEB_PORT` so the variable is expanded inside the container at runtime and not baked in by compose:

```
    healthcheck:
      test: wget -q --spider http://localhost:$$WEB_PORT || exit 1
```

### Building the Image

By default the build fetches the newest "LSA for Linux" release from Broadcom's website:

```
docker build -t lsa .
```

Docker caches the download step, so to pick up a release published after your last build, rebuild that stage with `--no-cache-filter builder`. To pin a specific release, pass its zip name:

```
docker build --build-arg VERSION=008.018.012.000_MR_8.18_AV1_LSA_Linux.zip -t lsa .
```

To check the latest release without building, run `./lsa-latest-url.sh` (requires `curl` and `jq`).

The `Build image` GitHub workflow does this weekly: it builds and pushes `<image>:latest` and `<image>:<LSA version>` only when that version is not on Docker Hub yet, and can also be started by hand. It needs the repository variable `DOCKER_IMAGE` (for example `mecjay12/lsa`) and the secrets `DOCKERHUB_USERNAME` and `DOCKERHUB_TOKEN`; without `DOCKER_IMAGE` it does nothing.

### Command Reference

<table>
	<thead>
		<tr>
			<th>Docker Run</th>
			<th rowspan=2>Required On*</th>
			<th rowspan=2>Effect</th>
		</tr>
		<tr>
			<th>Docker Compose</th>
		</tr>
	</thead>
	<tbody>
		<tr>
			<th align=left><pre>--detach</pre></th>
			<th rowspan=2>All</th>
			<th rowspan=2>Run the container in the background</th>
		</tr>
		<tr>
			<th align=left>N/A</th>
		</tr>
		<tr>
			<th align=left><pre>--cap-add SYS_ADMIN</pre></th>
			<th rowspan=2>Client</th>
			<th rowspan=2>Required on the host with the RAID card. Grants the container access to hardware PCI devices. If there is a more specific way to do this (like with --device) please let me know in a ticket.</th>
		</tr>
		<tr>
			<th align=left><pre>cap_add:<br>- SYS_ADMIN</pre></th>
		</tr>
		<tr>
			<th align=left><pre>--volume /DataDir:/opt/lsi/LSIStorageAuthority/conf</pre></th>
			<th rowspan=2>Server</th>
			<th rowspan=2>Mounts the config files to make the configuration persistant.</th>
		</tr>
		<tr>
			<th align=left><pre>volumes:<br>- /DataDir:/opt/lsi/LSIStorageAuthority/conf</pre></th>
		</tr>
		<tr>
			<th align=left><pre>--volume /LogsDir:/opt/lsi/LSIStorageAuthority/logs</pre></th>
			<th rowspan=2>Server</th>
			<th rowspan=2>Mounts the logs files to make the logs persistant.</th>
		</tr>
		<tr>
			<th align=left><pre>volumes:<br>- /LogsDir:/opt/lsi/LSIStorageAuthority/logs</pre></th>
		</tr>
		<tr>
			<th align=left><pre>--publish 2463:2463</pre></th>
			<th rowspan=2>Server</th>
			<th rowspan=2>Opens the port for the web interface. The default is 2463.</th>
		</tr>
		<tr>
			<th align=left><pre>ports:<br>- 2463:2463</pre></th>
		</tr>
		<tr>
			<th align=left><pre>--publish 9000:9000</pre></th>
			<th rowspan=2>Client, Optional</th>
			<th rowspan=2>Opens the port for remote management. The default port is 9000.</th>
		</tr>
		<tr>
			<th align=left><pre>ports:<br>- 9000:9000</pre></th>
		</tr>
		<tr>
			<th align=left><pre>--env TZ=America/New_York</pre></th>
			<th rowspan=2>Optional</th>
			<th rowspan=2>Sets timezone inside the container.</th>
		</tr>
		<tr>
			<th align=left><pre>environment:<br>- TZ=America/New_York</pre></th>
		</tr>
		<tr>
			<th align=left><pre>--env ROOT_PASSWORD="password"</pre></th>
			<th rowspan=2>Optional</th>
			<th rowspan=2>Sets the password for the root user to login to the web interface.</th>
		</tr>
		<tr>
			<th align=left><pre>environment:<br>- ROOT_PASSWORD=password</pre></th>
		</tr>
		<tr>
			<th align=left><pre>--env ADD_USERS_RW=<br>"readWriteUser:password user2:password"</pre></th>
			<th rowspan=2>Optional</th>
			<th rowspan=2>Creates additional users with read/write permission in the web interface. Users should be in username:password format with spaces between users.</th>
		</tr>
		<tr>
			<th align=left><pre>environment:<br>- ADD_USERS_RW=<br>readWriteUser:password user2:password</pre></th>
		</tr>
		<tr>
			<th align=left><pre>--env ADD_USERS_RO=<br>"readOnlyUser:password"</pre></th>
			<th rowspan=2>Optional</th>
			<th rowspan=2>Creates additional users with read-only permission in the web interface. Users should be in username:password format with spaces between users.</th>
		</tr>
		<tr>
			<th align=left><pre>environment:<br>- ADD_USERS_RO=<br>readOnlyUser:password</pre></th>
		</tr>
		<tr>
			<th align=left><pre>--device /dev/mpt2ctl:/dev/mpt2ctl</pre></th>
			<th rowspan=2>Optional</th>
			<th rowspan=2>Required to grant access from the container to older devices in IT mode</th>
		</tr>
		<tr>
			<th align=left><pre>devices:<br>- /dev/mpt2ctl:/dev/mpt2ctl</pre></th>
		</tr>
		<tr>
			<th align=left><pre>--device /dev/mpt3ctl:/dev/mpt3ctl</pre></th>
			<th rowspan=2>Optional</th>
			<th rowspan=2>Required to grant access from the container to newer devices in IT mode</th>
		</tr>
		<tr>
			<th align=left><pre>devices:<br>- /dev/mpt3ctl:/dev/mpt3ctl</pre></th>
		</tr>
		<tr>
			<th align=left><pre>--device /dev/megaraid_sas_ioctl_node:/dev/megaraid_sas_ioctl_node</pre></th>
			<th rowspan=2>Optional</th>
			<th rowspan=2>Required to grant access from the container to devices in RAID mode</th>
		</tr>
		<tr>
			<th align=left><pre>devices:<br>- /dev/megaraid_sas_ioctl_node:/dev/megaraid_sas_ioctl_node</pre></th>
		</tr>
		<tr>
			<th align=left><pre>mecjay12/lsa</pre></th>
			<th rowspan=2>All</th>
			<th rowspan=2>Pulls the latest stable version of this container.</th>
		</tr>
		<tr>
			<th align=left><pre>image: mecjay12/lsa</pre></th>
		</tr>
	</tbody>
</table>

* Client refers to the machine with the RAID card, Server refers to the machine hosting the web interface. A single machine can be both.

## Links

[Docker Hub](https://hub.docker.com/repository/docker/mecjay12/lsa/general)

[GitHub](https://github.com/MeCJay12/lsi-storage-authority/)
