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

### Database

- Every night, a job on the server runs `pg_dump` in its compressed format, checks that the file can be read, and uploads it with the date in its name. A failure at any step makes the job fail.
- An S3 lifecycle rule deletes backups after 30 days. The job itself deletes nothing.
- The server's key for the backup bucket can add files, but not read or delete them. The bucket keeps old versions for 30 days, so a file that is overwritten can be recovered. Restoring uses a different key that is not on the server.
- The owner is told when a night has no new backup. Without that, a job that stops unnoticed leaves no backups at all after 30 days.
- At most one day of changes is lost.

A backup of the local database is 1.4 MB, so 30 of them cost less than a cent a month.

### Images

- The image bucket keeps deleted and overwritten files for 30 days, the same time as the database backups. A restored database can then still get back the images it refers to.
- This does not protect against losing the bucket or the AWS account.

### Not backed up

- Kafka. After a restore, a new scrape fetches recent releases again. Messages that were waiting are lost.

## Restore

1. Start a new server with the saved secrets, and start only Postgres.
2. Load the newest backup with `pg_restore`.
3. Bring back images deleted since that backup.
4. Start the rest, sign in, and compare the number of releases, reviews and lists with the backup.
5. Run a scrape.

The restore is tested once before going live, and again after a major Postgres upgrade.

## Order of work

1. Write the backup and restore scripts, and test them locally against a second Postgres and the local S3.
2. Write the production Compose file, with HTTPS in front of the API and memory limits that fit 4 GB. Limit failed logins by address.
3. The owner creates the AWS account, server, buckets, keys and DNS records, or approves each step.
4. Deploy, take a backup, and restore it on a separate database.
5. Turn on the nightly backup and the daily scrape.
6. Import the old site when the owner says so, with a backup right before it.

## To decide

- The address of the API.
- How the owner is told about a missed backup.
- The AWS region.
- Whether to also take snapshots of the whole server, at $0.05 per GB a month. They make recovery quicker, but are not needed to get the data back.
