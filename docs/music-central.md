# music-central (planned)

Notes for building `music-central`. Nothing here is built yet.

## Decided

- Written in Go, so it can use the generated client from `music-contracts`.
- Owns the database (Postgres) and images (S3), and serves the REST API for the web and mobile apps.
- Has its own IDs for releases, artists and tags. MusicBrainz release, edition and artist IDs are stored as references.
- Consumes the `releases` and `legacy-albums` topics.
- Resolves every incoming item through `music-metadata`, then replaces its own data with the result. Incoming text is kept only while an item is pending, never as the record of a matched release.
- Because every item is resolved to the same MusicBrainz release, the same release from several sources needs no separate duplicate handling.
- Images come from what `music-metadata` returns, such as cover art URLs. Images in the old site's S3 bucket are not used.
- Cover images are copied into `music-central`'s own S3, not linked to the Cover Art Archive. Its URLs redirect to archive.org and took a median of 2 seconds in a test of 150 releases on 2026-12-20, up to about 8.
- A cover URL returning 404 means no cover has been uploaded yet. It happened for 4 of the 150, all released in 2025 or 2026. Try again later, about 3 times, 5 minutes apart. Retry a 429 after a pause.
- A release can have several covers, for example one from the Cover Art Archive and one an admin added. The one shown is marked by a flag on its row.
- A release with no cover after the retries is flagged so an admin can find it. An admin can add a cover by hand.
- Only one user exists in practice, but the data model supports any number of users.
- Each user authenticates with their own JWT, issued by `music-central`. Admin rights belong to a special admin account, such as a service account. All other users are regular users.
- Tags are one shared set. Tags with the same name share one entry. Each tag on a release records its source: a user, or MusicBrainz.
- Releases, artists and tags are shared catalog data. Scores, reviews and lists belong to a user and point at catalog releases.
- An item that `music-metadata` cannot match yet is stored as pending with its original text, hidden from the API, and retried about 3 times, 5 minutes apart. If it still does not match, it is escalated to an admin, who resolves it by hand, for example by choosing the MusicBrainz release. A migrated album's score and review are attached to the release once it resolves.

## Using music-metadata

- Call `MatchRelease` with the title, artists, kind and a `reference_date`. For scraped releases use `publish_date`. For migrated albums use the old release date.
- Store `edition_id` and `edition_note` with the release. Pass `edition_id` to `GetRelease`, or a deluxe edition gets the original's tracks.
- An empty `match` is normal for new music, because MusicBrainz may not list it yet. `UNAVAILABLE` and `DEADLINE_EXCEEDED` happen when MusicBrainz is busy. Both need a retry later.
- MusicBrainz allows about one request per second, so ingestion must be slow and patient. Set deadlines of about 30 seconds.
- Measured on 2026-12-20, about 88 to 92% of scraped releases matched, with no wrong matches found.
- MusicBrainz genres and ratings are CC BY-NC-SA, so non-commercial use only, with credit. Wikipedia text needs attribution through `source_url`.

## Open questions

- What the REST API looks like.
- How the admin sees and resolves escalated items and releases without a cover.
