# music-central

Design notes for `music-central`. Everything here is built except images (covers, profile pictures and uploads) and listening history.

## Decided

- Written in Go, so it can use the generated client from `music-contracts`.
- Owns the database (Postgres) and images (S3), and serves the REST API for the web and mobile apps.
- Has its own IDs for releases, artists and tags. MusicBrainz release group, edition, recording and artist IDs are stored as references.
- Consumes the `releases` and `legacy-albums` topics.
- Resolves every incoming item through `music-metadata`. Catalog data comes from `music-metadata`, never from the incoming title or artist text, which is kept only while an item is pending.
- Items that resolve to the same MusicBrainz release become one release, so the same release from several sources needs no separate duplicate handling.
- Images come from what `music-metadata` returns, such as cover art URLs. Images in the old site's S3 bucket are not used.
- Cover images are copied into `music-central`'s own S3, not linked to the Cover Art Archive. Its URLs redirect to archive.org and took a median of 2 seconds in a test of 150 releases on 2026-12-20, up to about 8.
- A cover URL returning 404 means no cover has been uploaded yet. It happened for 4 of the 150, all released in 2025 or 2026. Try again later, about 3 times, 5 minutes apart. Retry a 429 after a pause.
- A release can have several covers, for example one from the Cover Art Archive and one an admin added. The one shown is marked by a flag on its row.
- A release with no cover after the retries is flagged so an admin can find it. An admin can add a cover by hand.
- Only one user exists in practice, but the data model supports any number of users.
- Each user authenticates with their own JWT, issued by `music-central`. Admin rights belong to a special admin account, such as a service account. All other users are regular users.
- Tags are one shared set. Tags with the same name share one entry. Each tag on a release records its source: MusicBrainz, or added by hand. Hand-added tags are the admin's, including the tags migrated from the old site. Users do not have their own tags.
- Releases, artists and tags are shared catalog data. Reviews and lists belong to a user and point at catalog releases.
- Each edition is its own release. A deluxe edition and the original are separate releases with separate reviews.
- When a scraped title names an edition MusicBrainz does not have, so `edition_note` is set and `edition_id` is empty, the item is treated as the original release.
- Tracks are releases too. Any release can be reviewed.
- A user has at most one review per release, with a score from 0 to 100 and text. The score is required. The text is Markdown.
- A profile has a username, a display name, a profile picture and a bio. Users log in with the username.
- Charts always use the year a release came out, not the year it was reviewed. A reissue counts in its own edition's year, not the original's. Albums have one chart, and tracks and singles share another. EPs and every other type are in the album chart.
- Catalog data is fetched from `music-metadata` when an item is resolved. After that it changes only when the admin checks a release and applies an update, or edits it by hand. There is no scheduled refresh. An applied update overwrites hand edits.
- `music-central` knows nothing about the scraper. It only consumes its events, and cannot start a scrape.
- The source, link, publish date and special label (such as Pitchfork's Best New Album) are kept only for releases from `new-music-agg`, and shown only on the new music page.
- Every image served comes from `music-central`'s own S3. An image given by URL is fetched and uploaded to S3 first.
- An item that `music-metadata` cannot match yet is stored as pending with its original text, hidden from the API, and retried about 3 times, 5 minutes apart. If it still does not match, it is escalated to an admin, who resolves it by hand, for example by choosing the MusicBrainz release. A migrated album's score, review and tags are attached to the release once it resolves.

## Open questions

How it behaves today, until the owner decides otherwise:

- If two requests use the same refresh token at once, one succeeds and the session is then revoked, because a reused token looks stolen. Web and mobile apps must refresh once at a time.
- An access token keeps working for up to 15 minutes after logout or a password change. Disabling a user works at once.
- Failed logins are limited by username, not by address. One password tried across many usernames is not limited. Add a limit by address once hosting is chosen.
- A rematch is refused if a user reviewed both releases or a list contains both. The admin can delete a review, but only the list's owner can remove a list entry.
- An entry scraped again after its item was escalated is not tried again on its own.
- If two old albums resolve to the same release with different reviews, the second stays pending.

## Using music-metadata

- Call `MatchRelease` with the title, artists, kind and a `reference_date`. For scraped releases use `publish_date`. For migrated albums use the old release date.
- Store `edition_id` and `edition_note` with the release. Pass `edition_id` to `GetRelease`, or a deluxe edition gets the original's tracks and cover. With it, `cover_art_url` is the edition's own cover if MusicBrainz lists one, and otherwise the release group's.
- For a track, call `GetTrack` with the match's `recording_id`. It returns the title, artists, length and the releases the track appears on.
- An empty `match` is normal for new music, because MusicBrainz may not list it yet. `UNAVAILABLE` and `DEADLINE_EXCEEDED` happen when MusicBrainz is busy. Both need a retry later.
- MusicBrainz allows about one request per second, so ingestion must be slow and patient. Set deadlines of about 30 seconds.
- Measured on 2026-12-20, about 88 to 92% of scraped releases matched, with no wrong matches found.
- MusicBrainz genres and ratings are CC BY-NC-SA, so non-commercial use only, with credit. Wikipedia text needs attribution through `source_url`.

## REST API

JSON under `/v1`. Defined in `music.central.v1` in `music-contracts`, served with grpc-gateway, like `music-metadata`. The web and mobile apps can generate clients from `gen/openapi/music-central.swagger.json` there.

- Auth: `Authorization: Bearer <JWT>`, with a short-lived access token and a refresh token.
- Reads of the catalog, reviews, profiles and lists are public. Writes need a token. Everything under `/v1/admin` needs the admin account.
- Lists are paged with `page_size` and `page_token`. Responses carry `next_page_token`.
- Errors share one body with a code, a message and any per-field problems.
- Pending and dismissed items appear only under `/v1/admin`.

### Account

| Endpoint | Purpose |
| --- | --- |
| `POST /v1/auth/login` | Returns access and refresh tokens |
| `POST /v1/auth/refresh` | Swaps a refresh token for new tokens |
| `POST /v1/auth/logout` | Revokes the refresh token |
| `GET`, `PATCH /v1/me` | Your profile |
| `POST /v1/me/password` | Changes your password |
| `PUT`, `DELETE /v1/me/picture` | Sets your profile picture from an upload, or removes it |
| `POST /v1/uploads` | Returns a presigned S3 URL to upload an image to, for a profile picture or a cover |

There is no registration. The admin creates accounts and resets passwords. There is no email.

### Catalog

| Endpoint | Purpose |
| --- | --- |
| `GET /v1/releases` | Filters: artist, tag, type, release date range, MusicBrainz ID. Sorting |
| `GET /v1/releases/{id}` | Title, artists, dates, types, tags with their source, the shown cover, links, description, stats, tracks, and the other editions of the same release group |
| `GET /v1/artists/{id}`, `GET /v1/artists/{id}/releases` | An artist and their releases in the catalog |
| `GET /v1/tags`, `GET /v1/tags/{id}/releases` | The tag set, and releases with a tag |
| `GET /v1/search?q=` | Releases, artists, tags and lists in the catalog |
| `GET /v1/new-music` | Releases from `new-music-agg`, newest first, with their source, link, publish date and special label. Filters: source, special label, type, date |

### User data

| Endpoint | Purpose |
| --- | --- |
| `PUT`, `DELETE /v1/releases/{id}/review` | Your review. A second `PUT` replaces it |
| `GET /v1/releases/{id}/reviews` | Reviews of a release |
| `GET /v1/users/{id}`, `GET /v1/users/{id}/reviews` | A profile and its reviews |
| `GET /v1/users/{id}/charts?year=&kind=` | A user's albums, or tracks and singles, from one release year, ranked by score. `kind` is `CHART_KIND_ALBUM`, the default, or `CHART_KIND_TRACK` |
| `/v1/lists`, `/v1/lists/{id}` | Create, read, update and delete lists |
| `/v1/lists/{id}/items` | Add, remove and reorder releases in a list |
| `GET /v1/users/{id}/lists` | A user's lists |

### Admin

| Endpoint | Purpose |
| --- | --- |
| `GET /v1/admin/pending` | Unmatched releases, releases without a cover, and migrated albums with review text but no score. Filters: kind, source, status, date |
| `GET /v1/admin/pending/{id}` | Original text, source, link, retry history, and fresh candidates from `MatchRelease` |
| `POST /v1/admin/pending/{id}/resolve` | Links the item to a MusicBrainz release and edition. For a migrated album, also attaches its score, review and tags. An album with a review but no score needs a score here |
| `POST /v1/admin/pending/{id}/retry` | Retries now |
| `POST /v1/admin/pending/{id}/dismiss` | Removes junk from the queue |
| `GET /v1/admin/metadata/search?q=` | Searches `music-metadata`, to find MusicBrainz IDs |
| `POST /v1/admin/releases` | Adds a release by MusicBrainz ID |
| `GET /v1/admin/releases/{id}/metadata-diff` | Fetches the release from `music-metadata` now and compares it, field by field, with what is stored |
| `POST /v1/admin/releases/{id}/metadata-diff/apply` | Applies the update, or chosen fields of it |
| `PATCH /v1/admin/releases/{id}` | Edits fields by hand |
| `POST /v1/admin/releases/{id}/rematch` | Fixes a wrong match by moving its mentions, reviews and list entries to the right release |
| `POST /v1/admin/releases/{id}/tags`, `DELETE /v1/admin/releases/{id}/tags/{tag_id}` | Adds or removes a tag |
| `PATCH`, `DELETE /v1/admin/tags/{id}`, `POST /v1/admin/tags/{id}/merge` | Renames, deletes or merges tags |
| `GET /v1/admin/releases/{id}/covers` | All covers of a release |
| `POST /v1/admin/releases/{id}/covers` | Adds a cover, either from a presigned S3 upload or from a URL that `music-central` fetches into S3 |
| `PUT /v1/admin/releases/{id}/covers/{cover_id}/shown` | Sets the flag for the shown cover |
| `DELETE /v1/admin/releases/{id}/covers/{cover_id}` | Removes a cover |
| `GET`, `POST /v1/admin/users`, `PATCH /v1/admin/users/{id}` | Lists, creates and edits users, including password resets and disabling |
| `DELETE /v1/admin/reviews/{id}` | Removes a review |
| `GET /v1/admin/ingest` | Kafka lag, counts per source and the number pending |

The admin interface is not designed yet. The API only has to make it possible.

## Listening history (planned)

Users can link Spotify and Last.fm to their account, so that what they listen to is added automatically. Old listening data can probably be imported from a file, because the APIs may not reach far enough back. None of this is in the API yet.

Checked on 2026-12-27:

- Spotify's [recently played endpoint](https://developer.spotify.com/documentation/web-api/reference/get-recently-played) returns at most 50 items per request, so it has to be polled often.
- Spotify's [development mode](https://developer.spotify.com/documentation/web-api/tutorials/february-2026-migration-guide) needs the app owner to have Premium.
- Spotify users can [download their extended streaming history](https://support.spotify.com/us/article/understanding-your-data/), which covers the lifetime of the account, as JSON. This fits the import of old data.
- Last.fm's [`user.getRecentTracks`](https://www.last.fm/api/show/user.getRecentTracks) can be paged and filtered by time, up to 200 items a page.
- Last.fm's [API terms](https://www.last.fm/api/tos) require an active Pro account, allow only temporary storage, and forbid keeping a permanent copy. Storing Last.fm history permanently would need its consent.

Decided on 2026-12-27:

- Each play is kept in a history, and its album or track is added to the shared catalog.
- History never marks an album as listened to, because it is not always accurate. It can suggest that a user seems to have listened to an album. The album counts as listened to only when the user confirms it.
- History is private. A user can choose to share it.
- Last.fm is left out for now.

Spotify's terms conflict with this. The [developer terms](https://developer.spotify.com/terms), updated 2026-12-08, and the [developer policy](https://developer.spotify.com/policy), effective 2027-01-07, were read on 2026-12-27. They define a user's listening data as Spotify content, and:

- forbid storing Spotify content indefinitely or building databases of it (terms, IV.3.1.1)
- forbid analysing it for any purpose, including building user profiles or listening metrics (policy, III.13), which appears to rule out suggesting albums
- limit passing it to third parties (terms, IV.2.5), which may cover looking it up in MusicBrainz
- require deleting a user's data within 5 days of disconnecting (terms, V.8)

So automatic history through Spotify's API cannot be built as decided without Spotify's written agreement.

Not decided:

- Where history comes from instead. One option is only importing the file a user downloads from Spotify themselves. It does not come through the API, but whether Spotify's terms still apply to it has not been checked. Another is ListenBrainz, which `music-metadata` already uses for listen counts. Its API returns a user's listens, but its licence, its privacy options and whether it can collect plays from Spotify have not been checked.
- What makes it look like a user listened to an album, such as how many of its tracks were played.
