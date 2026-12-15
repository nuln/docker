# iCloud

An encrypted-credential iCloud backup image, based on [mandarons/icloud-docker](https://github.com/mandarons/icloud-docker). The Apple ID password is AES-encrypted before being written to disk, so **even with the data volume alone the password cannot be recovered** (the encryption passphrase `KEYRING_PASSPHRASE` exists only at runtime and is never written to disk).

## Build

The image is built automatically by CI (`.github/workflows/icloud.yml`) for multiple architectures (amd64/arm64) and pushed to:

```
ghcr.io/nuln/icloud:2.5.0
```

The version is pinned in `icloud/Dockerfile` (`ARG ICD_VERSION`, not `latest`) so builds are reproducible; bump it deliberately for a new upstream release. To build locally:

```bash
docker build -t ghcr.io/nuln/icloud:2.5.0 icloud
```

## Usage

```bash
cd icloud
cp .env.sample .env
# Fill KEYRING_PASSPHRASE in .env (generate a strong passphrase with `openssl rand -base64 24`)
docker compose up -d
```

First login (required, includes 2FA), run in the container terminal:

```sh
icloud --username=yourAppleID --session-directory=/config/session_data
```

Enter password + 2FA as prompted; after success, restart the container to sync automatically per `sync_interval`. (See the fnOS note below on why not to use `su-exec`.)

## Config

- `config/config.yaml`: set `app.credentials.username` to your Apple ID; for China region set `region: china`
- Backup data: `./data/drive/` (iCloud Drive), `./data/photos/` (Photos)
- Credential ciphertext: `./config/python_keyring/encrypted_keyring.json`

### Bark notifications (iOS push)

The image has Bark push built in (injected via a runtime monkey-patch, no upstream code changes). Fill the **full push URL** under `app.notifications.bark` in `config/config.yaml` (same level as `sync_summary`):

```yaml
app:
  notifications:
    sync_summary:
      enabled: true
    bark:
      url: "https://nulnul.cn/bark/yourBarkDeviceKey?isArchive=1&sound=minuet&group=icloud"
      title: "iCloud Sync"          # optional
```

- `url` is the address you get from "copy key" in the Bark App; you may append any custom params (`icon`, `sound`, `group`, `level`, `isArchive`, etc.) — the image only appends `/<title>/<body>` after it and **does not alter any of your existing params**.
- Official server example: `https://api.day.app/<key>?isArchive=1`; for self-hosted, change to your domain.
- Bark connects directly over HTTPS; a domestic NAS **needs no proxy** (unlike Telegram).

Three event types are pushed:

| Event | When | Gating |
|-------|------|--------|
| Sync summary | end of a sync cycle | `sync_summary.enabled: true` **and** real bytes transferred |
| 2FA challenge | Apple demands two-factor auth | always |
| Trust expiry | `trust_expiry_warn_days` (default 7) before Apple's ~90-day trust cookie expires | always |

- **Sync summary notifies only when data is actually synced**: the threshold is real transferred bytes `bytes_downloaded > 0` (plus upstream's `on_success` / `on_error` / `min_downloads` policy). Upstream 2.4.0 also fixed Drive's file count to compare the disk before/after rather than counting every re-checked file, but gating on bytes keeps Bark silent on 0 B cycles. The 2FA and trust-expiry alerts are exempt and always push.
- **Trust expiry** is upstream 2.0.0's pre-emptive warning, debounced to once per cookie lifetime, so it is not spammy. Tune the lead time with `app.trust_expiry_warn_days`.
- **2FA text is deliberately fnOS-safe**: it prints the plain in-container `icloud --session-directory=...` command rather than upstream's `docker exec ... su-exec abc icloud ...`, which fails on unprivileged hosts (no `CAP_SETGID`).
- **Other auth alerts**: upstream 2.5.0 routes security-key sign-in, missing stored credentials, and failed sign-in alerts through the same `notify.send`; Bark mirrors them with event-specific wording instead of a misleading 2FA command.

### Optional: embedded Web UI (upstream 2.0.0+, present in 2.5.0)

Off by default; this image inherits it unchanged. When enabled you get a dashboard plus on-device 2FA re-auth, and the 2FA / trust-expiry Bark messages gain a tappable link instead of only the CLI command.

```yaml
app:
  web_ui:
    enabled: true
    host: "127.0.0.1"              # default loopback; "0.0.0.0" needs a trusted proxy
    port: 8080
    public_url: "https://icloud.example.com"   # embedded in notifications
```

> ⚠️ **Security**: the UI has no login of its own — `POST /auth/password` accepts your Apple ID password in plaintext HTTP. The `127.0.0.1` default keeps it off the LAN. Only set `host: "0.0.0.0"` behind an authenticating reverse proxy (Cloudflare Access / Tailscale / Authelia). The port is **not** published by our `docker-compose.yml`; add a mapping yourself if you enable it.

State for the force-sync button and trust-expiry debounce lives in `/config` (inside the mounted `./config` volume), so it survives container recreation.

## fnOS / unprivileged Docker deployment notes

At **build time** the image fixes the built-in `abc` user's uid/gid to `1000:1001` (i.e. the fnOS default user `salute5611` = uid 1000 / gid 1001(Users)), so the in-container process naturally aligns with the host mount owner and **needs no root privilege, no `usermod`/`chown`/`su-exec` at runtime** (the upstream default entrypoint relies on these privileged ops and errors out under fnOS's restricted environment — which is why this image ships its own `entrypoint.sh`).

Deployment points:

1. **Mount directory ownership**: on fnOS, the `config` and `data` directories should be owned by `1000:1001` (your own user). If you previously created them as root or another user and ownership is wrong, in the fnOS terminal run:
   ```sh
   chown -R 1000:1001 /your/icloud/dir/config /your/icloud/dir/data
   ```
2. **PUID / PGID env vars**: you may set `PUID=1000`, `PGID=1001` (recorded only; the actual uid is baked into the image). If your fnOS user uid/gid is not 1000/1001, rebuild the image with `--build-arg APP_UID=xxx --build-arg APP_GID=xxx`.
3. **UMASK**: the custom entrypoint applies `UMASK` (default `022`) before starting the app, matching upstream 2.5.0; set `UMASK=002` in `.env` for group-writable files (`664`/`775`). Invalid values fall back to `022` with a warning. Note `docker exec` bypasses the entrypoint, so shells started that way keep Docker's `022` default.
4. **No `privileged` needed**: a normal container runs fine.

> If you see `Permission denied` after start, first `ls -ld <mount dir>` to confirm ownership is `1000:1001`; if not, fix it with the `chown` above.

## First login (required, includes 2FA)

After the container starts it is in a "waiting for login" state (log: `Password is not stored in keyring. Retrying login...`). Run in the container terminal:

```sh
icloud --username=yourAppleID --session-directory=/config/session_data
```

> **Note**: do not use `su-exec abc icloud ...`. Unprivileged environments like fnOS lack `CAP_SETGID`, so `su-exec` errors with `setgroups: Operation not permitted`. The current in-container user **is already `abc` (uid 1000)**, so just run `icloud` directly — no user switch needed.
>
> If you get `icloud: command not found`, use the absolute-path form:
> ```sh
> cd /app && PYTHONPATH=/app HOME=/home/abc python /app/src/main.py --username=yourAppleID --session-directory=/config/session_data
> ```

Enter password + 2FA as prompted; after success, restart the container to sync automatically per `sync_interval`.

## Notes

- `KEYRING_PASSPHRASE` must be the **same** on every start; if forgotten, you can only delete `config/python_keyring/` and log in again.
- `remove_obsolete` is always kept `false` (prevents server-side deletion from wiping local backups).
- Low-power defaults: `mem_limit 1g / cpus 2`; no exposed ports (sync is outbound).
