# Hosting plan

Planned by the owner on 2026-12-29. Nothing has been bought or set up yet.

## Where things run

| Part | Place |
| --- | --- |
| Web app | Static files on the owner's Apache host, at `music.ssingh.net` |
| API, scraper, metadata, Kafka and Postgres | Docker Compose on one AWS Lightsail server with 4 GB of memory, $24 a month on 2026-12-29 |
| Images | A public AWS S3 bucket |
| Database backups | A separate, private AWS S3 bucket |

- The API needs an address under `ssingh.net`, or the browser does not send the sign-in cookie. `api.music.ssingh.net` is suggested, not decided.
- Only HTTPS and SSH are open on the server. Postgres and Kafka are not reachable from the internet.
- The local `s3` and `web` containers are not used in production.
- The server's secrets are not in the backups. The owner keeps a copy of them in a safe place, because a new server needs them.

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

1. Create the AWS side. Bucket names are unique across all of AWS. This creates both buckets, two users without keys, and the alert:

   ```sh
   aws cloudformation deploy --template-file deploy/aws/storage.yaml --stack-name music-storage \
     --capabilities CAPABILITY_IAM \
     --parameter-overrides BackupBucketName=... ImageBucketName=... AlertEmail=...
   ```

2. Open the email from AWS and confirm the address. No alerts are sent before that. The alarm goes off once until the first backup is made.
3. Create an access key for the backup user, and one for the restore user. Keep the second one off the server.
4. On the server, with this repo in `/opt/music-platform` and version 2 of the AWS command line installed:

   ```sh
   sudo install -D -m 600 deploy/backup/backup.env.example /etc/music-platform/backup.env
   sudo nano /etc/music-platform/backup.env
   sudo cp deploy/backup/music-backup.service deploy/backup/music-backup.timer /etc/systemd/system/
   sudo systemctl daemon-reload
   sudo systemctl enable --now music-backup.timer
   sudo systemctl start music-backup.service
   sudo journalctl -u music-backup.service
   ```

`music-central` needs its own key for the image bucket. The template does not make one yet.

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

## Order of work

1. Done on 2026-12-29: the backup and restore scripts, tested locally.
2. Write the production Compose file, with HTTPS in front of the API and memory limits that fit 4 GB. Limit failed logins by address.
3. The owner creates the AWS account, server, buckets, keys and DNS records, or approves each step.
4. Deploy, take a backup, and restore it on a separate database. Check that the server's key cannot read or delete a backup, and that the alert arrives when a day has no backup.
5. Turn on the nightly backup and the daily scrape.
6. Import the old site when the owner says so, with a backup right before it.

## To decide

- The address of the API.
- The AWS region.
- Whether to also take snapshots of the whole server, at $0.05 per GB a month. They make recovery quicker, but are not needed to get the data back.
