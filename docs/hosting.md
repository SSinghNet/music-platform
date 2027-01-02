# Hosting plan

Planned by the owner on 2026-12-29. Nothing has been bought or set up yet.

## Where things run

| Part | Place |
| --- | --- |
| Web app | Static files on the owner's Apache host, at `music.ssingh.net` |
| API, scraper, metadata, Kafka and Postgres | Docker Compose on one AWS Lightsail server with 4 GB of memory, $24 a month on 2026-12-29 |
| Images | A public AWS S3 bucket |
| Database backups | A separate, private AWS S3 bucket |

- The API is at `musicapi.ssingh.net`, chosen by the owner on 2026-12-30. It must be under `ssingh.net`, or the browser does not send the sign-in cookie.
- Only HTTPS and SSH are open on the server. Postgres and Kafka are not reachable from the internet.
- The local `s3` and `web` containers are not used in production.
- The server's secrets are not in the backups. The owner keeps a copy of them in a safe place, because a new server needs them.

## Create the AWS side

Do this before starting the server, because the API stores its images there.

1. Create the AWS side. Bucket names are unique across all of AWS. This creates both buckets, three users without keys, and the alert:

   ```sh
   aws cloudformation deploy --template-file deploy/aws/storage.yaml --stack-name music-storage \
     --capabilities CAPABILITY_IAM \
     --parameter-overrides BackupBucketName=... ImageBucketName=... AlertEmail=...
   ```

2. Open the email from AWS and confirm the address. No alerts are sent before that. The alarm goes off once until the first backup is made.
3. Create an access key for the image user, shown as `ImageUserName` in the stack's outputs. It becomes `S3_ACCESS_KEY_ID` and `S3_SECRET_ACCESS_KEY` in `.env`.

## Set up the server

These steps are for Ubuntu 26.04, signed in as the user that the provider created. They were run on 2027-01-01 on a simulated server. Not tested there: the swap file, signing in over SSH, the restart at night, and everything at the provider.

1. Give the server a fixed IP address, and point the DNS record of the API to it.
2. In the provider's firewall, open TCP port 443 for everyone and port 22 for SSH, and close everything else, also port 80. If your own address never changes, open port 22 only for that address. Use the provider's firewall and not `ufw`, because Docker's ports go past `ufw`.
3. Update the system and install what the next steps need:

   ```sh
   sudo apt update && sudo apt upgrade -y
   sudo apt install -y ca-certificates curl git unattended-upgrades awscli
   ```

4. Install Docker from its own package source:

   ```sh
   sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
   sudo tee /etc/apt/sources.list.d/docker.sources <<END
   Types: deb
   URIs: https://download.docker.com/linux/ubuntu
   Suites: $(. /etc/os-release && echo "$VERSION_CODENAME")
   Components: stable
   Architectures: $(dpkg --print-architecture)
   Signed-By: /etc/apt/keyrings/docker.asc
   END
   sudo apt update
   sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
   sudo usermod -aG docker "$USER"
   ```

   Sign out and in again, so that `docker` works without `sudo`. Anyone in the `docker` group has full control of the server.

5. Allow SSH only with a key. Before this, check that you can sign in with your key:

   ```sh
   sudo tee /etc/ssh/sshd_config.d/00-keys-only.conf <<END
   PasswordAuthentication no
   KbdInteractiveAuthentication no
   PermitRootLogin no
   END
   sudo systemctl restart ssh
   sudo sshd -T | grep -E '^(passwordauthentication|kbdinteractiveauthentication|permitrootlogin) '
   ```

   All three lines must end with `no`. Keep this session open until a second one works.

6. Install updates of the system and Docker automatically. If one needs a restart, the server restarts at 09:00 in its own time zone, usually UTC, between the backup and the scrape. The API is down meanwhile, and also for a moment when Docker is updated:

   ```sh
   sudo tee /etc/apt/apt.conf.d/52-music-platform <<'END'
   APT::Periodic::Update-Package-Lists "1";
   APT::Periodic::Unattended-Upgrade "1";
   Unattended-Upgrade::Origins-Pattern { "site=download.docker.com"; };
   Unattended-Upgrade::Automatic-Reboot "true";
   Unattended-Upgrade::Automatic-Reboot-Time "09:00";
   END
   sudo unattended-upgrade --dry-run --debug
   ```

7. Add a swap file of 2 GB, because building images needs up to about 2 GB of memory next to the running platform:

   ```sh
   sudo fallocate -l 2G /swapfile
   sudo chmod 600 /swapfile
   sudo mkswap /swapfile
   sudo swapon /swapfile
   echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
   swapon --show
   ```

8. Keep logs across restarts, 500 MB at most:

   ```sh
   sudo mkdir -p /etc/systemd/journald.conf.d
   sudo tee /etc/systemd/journald.conf.d/size.conf <<END
   [Journal]
   Storage=persistent
   SystemMaxUse=500M
   END
   sudo systemctl restart systemd-journald
   ```

9. Get this repo:

   ```sh
   sudo install -d -o "$USER" /opt/music-platform
   git clone --recurse-submodules https://github.com/SSinghNet/music-platform /opt/music-platform
   ```

## Production Compose file

`deploy/production/compose.yaml` is added on top of `docker-compose.yml`. It puts Caddy in front of the API, leaves out the local `s3` and `web` containers, uses AWS S3 for images, and refuses to start without its secrets.

- Caddy gets and renews the certificate for `musicapi.ssingh.net` by itself, over port 443. Port 80 stays closed, so `http://` addresses do not work.
- The memory limits add up to about 2.5 GB, which leaves about 1.5 GB of the server for the system and for building images.
- Every other port is open only to the server itself.
- Do not add an IPv6 (`AAAA`) record for the API. Caddy listens on IPv4 only, because Docker can hide the address of IPv6 clients, and then they would all share one login limit.
- Do not put another proxy, such as a CDN, in front of Caddy without changing how it finds the client's address. See ADR 17 in `music-central`.

It was tested on 2026-12-30 on a computer with a certificate of its own. Getting a real certificate and using AWS S3 are not tested yet.

To start it on the server, with this repo in `/opt/music-platform`, the AWS side created, the DNS record in place and port 443 open:

```sh
cp deploy/production/env.example .env
chmod 600 .env
nano .env
docker compose up --build -d
```

`COMPOSE_FILE` in `.env` makes every `docker compose` command, and the backup scripts, use both files. `POSTGRES_PASSWORD` may have only letters and digits. Make `JWT_SECRET` with `openssl rand -hex 32`. Set `ADMIN_USERNAME` and `ADMIN_PASSWORD` before the first start, or there is no admin account. `IMAGES_URL` is the public address of the image bucket, such as `https://BUCKET.s3.REGION.amazonaws.com`.

Build the web app for the Apache host with `VITE_API_URL=https://musicapi.ssingh.net npm run build`, and add `https://music.ssingh.net/callback` in Spotify's dashboard.

After a Kafka update, the version before it can still be started on the same volume. That ends with `kafka-features.sh upgrade`, so run that only when going back is no longer wanted.

## Backups

The scripts are in `deploy/backup`, and the AWS side is in `deploy/aws/storage.yaml`. They are tested on a computer, not on AWS yet.

### Database

- Every night at 07:30 UTC, `backup.sh` runs `pg_dump` inside the Postgres container, reads the whole file back to check it, and uploads it as `database/music-<time in UTC>.dump`. If any step fails, the job fails. It is tried again after 15 minutes, up to 3 times.
- A run missed because the server was off starts when it is back on. Two backups never run at the same time.
- S3 hides a backup after 30 days and keeps it as an old version for 30 more. The job itself deletes nothing.
- The server's key can add backups and report them, but not read, list or delete them. Restoring uses a different key that is not on the server.
- After each upload the job reports a success to CloudWatch. If none arrives for about 26 hours, AWS sends an email, also when the server is off. Without that, a job that stops unnoticed leaves no backups in the end.
- At most about one day of changes is lost.

On 2026-12-29 a backup of the local database was 1.5 MB, so all of them together cost about a cent a month or less.

### Images

- The image bucket keeps deleted files for 30 days, so a restored database can get back the images it refers to. Deleted files in `uploads/` are kept for 1 day.
- An image that a user replaces or deletes is no longer public, but stays in the bucket for those 30 days.
- This does not protect against losing the bucket or the AWS account.

### Not backed up

- Kafka. After a restore, a new scrape fetches recent releases again. Messages that were waiting are lost.
- The server's secrets, see above.

## Set up backups

First create the AWS side, see above.

1. Create an access key for the backup user, and one for the restore user. Keep the second one off the server.
2. On the server, with this repo in `/opt/music-platform` and version 2 of the AWS command line installed:

   ```sh
   sudo install -D -m 600 deploy/backup/backup.env.example /etc/music-platform/backup.env
   sudo nano /etc/music-platform/backup.env
   sudo cp deploy/backup/music-backup.service deploy/backup/music-backup.timer /etc/systemd/system/
   sudo systemctl daemon-reload
   sudo systemctl enable --now music-backup.timer
   sudo systemctl start music-backup.service
   sudo journalctl -u music-backup.service
   ```

## Restore

1. On a new server, put the saved secrets in place and start only Postgres: `docker compose up -d --wait postgres`. On the same server, stop `central` first.
2. Set `BACKUP_BUCKET`, `IMAGE_BUCKET`, `AWS_DEFAULT_REGION` and the restore user's key in the shell, as root.
3. Run `deploy/backup/restore.sh latest`, or give the name of a backup such as `database/music-20270131T073000Z.dump`, or the full path of a file. If the database already has data, it refuses unless you add `--replace`.
4. Bring back the images deleted since that backup, with the time from its name: `deploy/backup/restore-images.sh 20270131T073000Z`.
5. Start the rest, sign in, and check the newest reviews and lists. Then run a scrape.
6. Remove the restore key from the shell.

The backup is loaded into a new database, which takes the place of the old one only when everything worked. With `--replace` the old one is kept under another name, which the script prints. Drop it when it is no longer needed.

The restore is tested once on the server before going live, and again after a major Postgres upgrade.

## Test the scripts

`deploy/backup/test/run.sh` needs only Docker. It starts its own Postgres and S3, makes a backup, restores it, compares every row, and tries failures such as a full disk, a damaged backup and a database that stops halfway. It takes about 3 minutes and removes everything afterwards. Give it the full path of a `.dump` file to test with that data.

It gives the test container control of Docker, and does not test the AWS rules, keys or email.

## Set up the daily scrape

The timer in `deploy/scrape` asks the scraper for one page of each site every day at 12:00 UTC. One page is about 280 releases. In the local data of 2026-12-30, no site had more than 10 on one day. A run missed because the server was off starts when it is back on.

If the scraper cannot be reached, is already running or cannot reach Kafka, the request is sent again after 15 minutes, up to 3 times. The timer only starts the scrape. Whether it worked is shown under the scrape jobs on the admin page.

On the server, with this repo in `/opt/music-platform` and the platform running:

```sh
cd /opt/music-platform
sudo cp deploy/scrape/music-scrape.service deploy/scrape/music-scrape.timer /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now music-scrape.timer
sudo systemctl start music-scrape.service
sudo journalctl -u music-scrape.service
```

The units are checked with `systemd-analyze verify`, and the request was tested against a stand-in for the scraper. The timer has not run on a server yet.

## Order of work

1. Done on 2026-12-29: the backup and restore scripts, tested locally.
2. Done on 2026-12-30: the production Compose file, with HTTPS in front of the API and memory limits that fit 4 GB, and the limit on failed logins by address.
3. The owner creates the AWS account, server, buckets, keys and DNS records, or approves each step.
4. Deploy, take a backup, and restore it on a separate database. Check that the server's key cannot read or delete a backup, and that the alert arrives when a day has no backup.
5. Turn on the nightly backup and the daily scrape.
6. Import the old site when the owner says so, with a backup right before it.

## To decide

- The AWS region.
- Whether to also take snapshots of the whole server, at $0.05 per GB a month. They make recovery quicker, but are not needed to get the data back.
