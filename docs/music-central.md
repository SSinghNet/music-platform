# music-central

Design notes for `music-central`. Everything here is built.

## Decided

- Written in Go, so it can use the generated client from `music-contracts`.
- Owns the database (Postgres) and images (S3), and serves the REST API for the web and mobile apps.
- Has its own IDs for releases, artists and tags. MusicBrainz release group, edition, recording and artist IDs are stored as references.
- Consumes the `releases`, `legacy-albums` and `scrape-jobs` topics.
- Resolves every incoming item through `music-metadata`. Catalog data comes from `music-metadata`, never from the incoming title or artist text, which is kept only while an item is pending.
- Items that resolve to the same MusicBrainz release become one release, so the same release from several sources needs no separate duplicate handling.
- Images come from what `music-metadata` returns, such as cover art URLs. Images in the old site's S3 bucket are not used.
- Cover images are copied into `music-central`'s own S3, not linked to the Cover Art Archive. Its URLs redirect to archive.org and took a median of 2 seconds in a test of 150 releases on 2026-12-20, up to about 8.
- A cover URL returning 404 means no cover has been uploaded yet. It happened for 4 of the 150, all released in 2025 or 2026. Try again later, about 3 times, 5 minutes apart. Retry a 429 after a pause.
- A release has the record labels of its edition, and a track those of its release group. An admin can correct them, and rename or merge labels. Labels have a country, years, links and owners from MusicBrainz, and a description from Wikipedia. See ADR 16 in `music-central`.
- A release can have several covers, for example one from the Cover Art Archive and one an admin added. The one shown is marked by a flag on its row.
- Images are stored at most 1200 pixels on their longest side. Covers also have a copy of at most 640 pixels, for cards and lists. See ADRs 6 and 15 in `music-central`.
- An outage does not count as one of the retries for a cover.
- An artist photo, small cover or lookup that fails for good is kept with its error until an admin retries it. See ADR 18 in `music-central`.
- Artist photos come from Wikimedia Commons, through `music-metadata`, with the author and license. Apps must show that credit with the photo on the artist's page, and link other uses of the photo to it.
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
- The charts of everyone follow the same rules. They rank releases by the average of all their scores, the one shown on release pages. With the same average, more scores rank higher. With the same number too, releases share a rank. One score is enough.
- Catalog data is fetched from `music-metadata` when an item is resolved. After that it changes only when the admin checks a release and applies an update, or edits it by hand. There is no scheduled refresh, except that an album saved while Wikipedia or ListenBrainz was unavailable is looked up again until its description and listening counts are complete. An applied update overwrites hand edits.
- `music-central` only consumes the scraper's events, and cannot start a scrape. It keeps the newest 500 scrape jobs with their results, so an admin can see when a site stops working.
- The source, link, publish date and special label (such as Pitchfork's Best New Album) are kept only for releases from `new-music-agg`, and shown on the new music page and on the release's own page. The owner asked for them on release pages too.
- Every image served comes from `music-central`'s own S3. An image given by URL is fetched and uploaded to S3 first.
- An item that `music-metadata` cannot match yet is stored as pending with its original text, hidden from the API, and retried about 3 times, 5 minutes apart. If it still does not match, it is escalated to an admin, who resolves it by hand, for example by choosing the MusicBrainz release. A migrated album's score, review and tags are attached to the release once it resolves.
- An outage of `music-metadata` or MusicBrainz does not count as one of those retries. The item stays pending and is tried again until there is an answer.

## Open questions

How it behaves today, until the owner decides otherwise:

- If two requests use the same refresh token at once, one succeeds and the session is then revoked, because a reused token looks stolen. Web and mobile apps must refresh once at a time.
- An access token keeps working for up to 15 minutes after logout or a password change. Disabling a user works at once.
- Failed logins are limited to 20 in 15 minutes for each address, and 100 for each username. One address cannot block a username. See ADR 17 in `music-central`.
- A rematch is refused if a user reviewed both releases or a list contains both. The admin can delete a review, but only the list's owner can remove a list entry.
- An entry scraped again after its item was escalated is not tried again on its own. An admin can retry it, or every escalated item at once.
- If two old albums resolve to the same release with different reviews, the second stays pending.

## Using music-metadata

- Call `MatchRelease` with the title, artists, kind and a `reference_date`. For scraped releases use `publish_date`. For migrated albums use the old release date.
- Store `edition_id` and `edition_note` with the release. Pass `edition_id` to `GetRelease`, or a deluxe edition gets the original's tracks and cover. With it, `cover_art_url` is the edition's own cover if MusicBrainz lists one, and otherwise the release group's.
- For a track, call `GetTrack` with the match's `recording_id`. It returns the title, artists, length and the releases the track appears on.
- An empty `match` is normal for new music, because MusicBrainz may not list it yet. `UNAVAILABLE`, `DEADLINE_EXCEEDED` and `RESOURCE_EXHAUSTED` happen when MusicBrainz is busy. All need a retry later, and only an empty `match` counts as one of the 3 tries.
- MusicBrainz allows about one request per second, so ingestion must be slow and patient. Set deadlines of about 30 seconds. On 2026-12-27 it refused about half of all requests, and importing a release took about 13 seconds.
- Imports send the gRPC metadata `music-priority: background`, so lookups made for a person go first.
- Measured on 2026-12-20, about 88 to 92% of scraped releases matched, with no wrong matches found.
- MusicBrainz genres and ratings are CC BY-NC-SA, so non-commercial use only, with credit. Wikipedia text needs attribution through `source_url`.

## REST API

JSON under `/v1`. Defined in `music.central.v1` in `music-contracts`, served with grpc-gateway, like `music-metadata`. The web and mobile apps can generate clients from `gen/openapi/music-central.swagger.json` there.

- Auth: `Authorization: Bearer <JWT>`, with a short-lived access token and a refresh token. The web app gets the refresh token in an `HttpOnly` cookie, by logging in with `refresh_token_in_cookie`. Mobile apps get it in the body. See ADR 7 in `music-central`.
- Answers with several reviews send the first 1,000 characters of each text, and `text_cut` says when there is more. See ADR 22 of `music-central`.
- Reads of the catalog, reviews, profiles and lists are public. Writes need a token. Everything under `/v1/admin` needs the admin account.
- Lists are paged with `page_size` and either `page`, a number that starts at 1, or `page_token`. Responses carry `next_page_token` and `total_size`, the number of entries on all pages. Search has a total for each type instead. The MusicBrainz search for admins has no total and takes only `page_token`.
- An artist has a type, such as person or group, from MusicBrainz. Artists in lists carry the credit of their photo.
- A release in a list, a review, a chart or any other answer carries its tags with their source, by name, as on the release itself.
- Errors share one body with a code, a message and any per-field problems.
- Account, `/v1/me` and admin answers are sent with `Cache-Control: no-store`.
- A Spotify call without a working link fails with the reason `SPOTIFY_NOT_LINKED`.
- Pending and dismissed items appear only under `/v1/admin`.

### Account

| Endpoint | Purpose |
| --- | --- |
| `POST /v1/auth/login` | Returns access and refresh tokens |
| `POST /v1/auth/refresh` | Swaps a refresh token for new tokens |
| `POST /v1/auth/logout` | Revokes the refresh token |
| `GET`, `PATCH /v1/me` | Your profile |
| `POST /v1/me/password` | Changes your password. 10 attempts in 15 minutes |
| `GET /v1/me/sessions`, `DELETE /v1/me/sessions/{id}`, `POST /v1/me/sessions/end-others` | Your sessions with their start and last use, and ending one or all others. The device and place are not recorded. See ADR 11 in `music-central` |
| `PUT`, `DELETE /v1/me/picture` | Sets your profile picture from an upload, or removes it |
| `POST /v1/uploads` | Returns a presigned S3 URL to upload an image to, for a profile picture or a cover. 20 an hour, without a limit for admins |

There is no registration. The admin creates accounts and resets passwords. There is no email.

### Catalog

| Endpoint | Purpose |
| --- | --- |
| `GET /v1/releases` | Filters: artist, tag, type, release date range, MusicBrainz ID. Sorting |
| `GET /v1/releases/{id}` | Title, artists, dates, types, tags with their source, the shown cover, links, description, stats, tracks, the other editions of the same release group, and every source that picked it up as new music, newest first, with its link, publish date and special label |
| `GET /v1/artists` | Artists credited on a release in the catalog, by sort name. Artists credited only on a track of an album are left out, but search finds them |
| `GET /v1/artists/{id}`, `GET /v1/artists/{id}/releases` | An artist and their releases in the catalog |
| `GET /v1/tags`, `GET /v1/tags/{id}`, `GET /v1/tags/{id}/releases` | The tag set by name or number of releases, one tag, and releases with a tag |
| `GET /v1/record-labels`, `GET /v1/record-labels/{id}`, `GET /v1/record-labels/{id}/releases` | The record labels by name or number of releases, one label with its details, and its releases. The ID of a merged label leads to the one it was merged into |
| `GET /v1/search?q=` | Releases, artists, tags and lists in the catalog |
| `GET /v1/new-music` | Releases from `new-music-agg`, newest first, with their source, link, publish date and special label. Filters: source, special label, type, date |
| `GET /v1/new-music/filters` | The sources and special labels that new music in the catalog has, to offer as filters |

### User data

| Endpoint | Purpose |
| --- | --- |
| `PUT`, `DELETE /v1/releases/{id}/review` | Your review. A second `PUT` replaces it |
| `GET /v1/releases/{id}/reviews` | Reviews of a release |
| `GET /v1/reviews` | The reviews of all users, newest first, with or without text. Public |
| `GET /v1/reviews/{id}` | One review with its full text, its user and release. Public |
| `GET /v1/me/release-states?release_ids=` | Your review of each of up to 100 releases, since when it counts as listened to, whether you marked it, and since when it is on your list to listen to. Sends the full text of the review when asked for one release, because the edit form of `music-web` takes it from there |
| `GET /v1/users/{id}`, `GET /v1/users/{id}/reviews` | A profile and its reviews |
| `GET /v1/usernames/{username}` | A profile, found by username |
| `GET /v1/charts?year=&kind=` | The albums, or tracks and singles, from one release year, ranked by the average score of everyone, with the average and the number of scores. `kind` as in a user's chart. Public |
| `GET /v1/chart-years?kind=` | The years that the charts of everyone have entries for. Public |
| `GET /v1/users/{id}/charts?year=&kind=` | A user's albums, or tracks and singles, from one release year, ranked by score. `kind` is `CHART_KIND_ALBUM`, the default, or `CHART_KIND_TRACK` |
| `GET /v1/users/{id}/chart-years?kind=` | The years that a user's chart has entries for |
| `PUT`, `DELETE /v1/releases/{id}/listened`, `GET /v1/me/listened` | Marks a release as listened to, and lists what you listened to. A release you reviewed counts as listened to without a mark |
| `PUT`, `DELETE /v1/releases/{id}/to-listen`, `GET /v1/me/to-listen` | Your private list of releases to listen to, newest first. Marking a release as listened to or reviewing it takes it off |
| `GET`, `DELETE /v1/me/spotify` | Whether Spotify is linked, and unlinking it |
| `POST /v1/me/spotify/link`, `POST /v1/me/spotify/link/complete` | Links Spotify |
| `GET /v1/me/spotify/plays` | What you are playing now and played recently |
| `POST /v1/me/spotify/releases` | Adds an album or track you picked from your plays to the catalog |
| `/v1/lists`, `/v1/lists/{id}` | Create, read, update and delete lists |
| `/v1/lists/{id}/items` | Add, remove and reorder releases in a list |
| `GET /v1/users/{id}/lists` | A user's lists |
| `GET /v1/users/{id}/statistics?year=` | Counts, averages, score ranges, months, decades, top tags, labels and artists, and the highest and lowest reviews, for all time or one year. From reviews only, because listened marks are private |
| `GET /v1/me/lists?release_id=` | Your lists, and which of them hold a release |

### Admin

| Endpoint | Purpose |
| --- | --- |
| `GET /v1/admin/pending` | Unmatched releases, releases without a cover, and migrated albums with review text but no score. Filters: text, kind, source, status, date |
| `GET /v1/admin/pending/{id}` | Original text, source, link, retry history, and fresh candidates from `MatchRelease` |
| `GET /v1/admin/pending/{id}/candidates` | Only the candidates, since asking MusicBrainz is slow. `without_candidates=true` leaves them out of the call above |
| `GET /v1/admin/pending/filters` | The sources that pending items have |
| `POST /v1/admin/pending/{id}/resolve` | Links the item to a MusicBrainz release and edition. For a migrated album, also attaches its score, review and tags. An album with a review but no score needs a score here |
| `POST /v1/admin/pending/{id}/retry` | Retries now, with 3 new tries |
| `POST /v1/admin/pending/retry` | Retries every escalated unmatched release with 3 new tries, or only those from chosen sources. Malformed items are left alone |
| `POST /v1/admin/pending/{id}/dismiss`, `POST /v1/admin/pending/dismiss` | Removes one junk item from the queue, or up to 100 |
| `POST /v1/admin/pending/{id}/restore` | Brings a dismissed item back |
| `GET /v1/admin/metadata/search?q=&type=` | Searches `music-metadata`, to find MusicBrainz IDs. `type` limits it to albums, EPs, singles, tracks or artists, such as `METADATA_SEARCH_TYPE_EP`. Without it, releases of every type and artists are found. Releases and tracks are found by title and artist. A track is listed with its own title, not its album's |
| `GET /v1/admin/metadata/release-groups/{id}/editions` | The editions of a MusicBrainz release group, to pick one |
| `POST /v1/admin/releases` | Adds a release by MusicBrainz ID |
| `GET /v1/admin/releases/{id}/metadata-diff` | Fetches the release from `music-metadata` now and compares it, field by field, with what is stored |
| `POST /v1/admin/releases/{id}/metadata-diff/apply` | Applies the update, or chosen fields of it |
| `PATCH /v1/admin/releases/{id}` | Edits fields by hand, including the length and the tracks |
| `DELETE /v1/admin/releases/{id}` | Deletes a release that no review, listened mark, to-listen entry, list or open pending item uses. See ADR 10 in `music-central` |
| `PATCH /v1/admin/artists/{id}` | Edits an artist's name, sort name and bio. An edited field is no longer updated from `music-metadata`. See ADR 9 in `music-central` |
| `GET /v1/admin/artists/{id}/edits`, `POST /v1/admin/artists/{id}/edits/reset` | Lists the fields of an artist that were edited by hand, and hands them back to `music-metadata` |
| `PUT`, `DELETE /v1/admin/artists/{id}/image` | Sets an artist's photo with its credit, or removes it |
| `POST /v1/admin/releases/{id}/rematch` | Fixes a wrong match by moving its mentions, reviews and list entries to the right release |
| `POST /v1/admin/releases/{id}/tags`, `DELETE /v1/admin/releases/{id}/tags/{tag_id}` | Adds or removes a tag |
| `PATCH`, `DELETE /v1/admin/tags/{id}`, `POST /v1/admin/tags/{id}/merge` | Renames, deletes or merges tags |
| `PATCH /v1/admin/record-labels/{id}`, `POST /v1/admin/record-labels/{id}/merge` | Renames or merges record labels. An empty name brings back the one from MusicBrainz |
| `GET /v1/admin/releases/{id}/covers` | All covers of a release |
| `POST /v1/admin/releases/{id}/covers` | Adds a cover, either from a presigned S3 upload or from a URL that `music-central` fetches into S3 |
| `PUT /v1/admin/releases/{id}/covers/{cover_id}/shown` | Sets the flag for the shown cover |
| `DELETE /v1/admin/releases/{id}/covers/{cover_id}` | Removes a cover |
| `GET`, `POST /v1/admin/users`, `GET`, `PATCH /v1/admin/users/{id}` | Searches, creates and edits users, including password resets and disabling |
| `DELETE /v1/admin/users/{id}/picture`, `DELETE /v1/admin/users/{id}/login-block` | Removes a profile picture, or lets a user sign in again after too many failed tries |
| `GET /v1/admin/reviews?q=` | Every review, newest first. `q` searches the title and artists of the release and the names of the reviewer, not the text of the review |
| `DELETE /v1/admin/reviews/{id}` | Removes a review |
| `GET /v1/admin/ingest` | Kafka lag, counts per source, the number pending, and what is done, waiting, retrying and failed in each background queue |
| `GET /v1/admin/queue-failures?kind=` | What failed for good in one background queue, with the error. Failed covers are pending items, and link to them |
| `POST /v1/admin/queue-failures/retry` | Tries up to 100 failures of one queue again, or all of them |
| `GET /v1/admin/scrape-jobs` | Recent scrape jobs, with the releases found and any errors for each site |

The admin pages of `music-web` use all of these.

## Spotify listening

A user links Spotify to their account and sees what they are playing now and their last 50 plays, so it is easy to find something to review or mark as listened to.

- Plays are fetched when the user looks, and never stored. See ADR 5 in `music-central`.
- Seeing something there does not mean it was listened to. An album or track counts as listened to only when the user marks or reviews it. Marks are private.
- Picking an album or track looks it up in MusicBrainz and adds it to the catalog.
- Last.fm and importing old history are left out.

For the web and mobile apps:

- `StartSpotifyLink` returns the address to send the user to. Spotify then opens the redirect address, a page of the web app, with `code` and `state`. That page sends both to `CompleteSpotifyLink` while the user is signed in.
- Spotify's [design guidelines](https://developer.spotify.com/documentation/design) require the Spotify logo next to its content, links back to Spotify, uncropped covers, and at most 20 items in a set.
- Users have to link again about every 6 months.

Limits of the Spotify app, which is on the Personal tier:

- Only the owner and up to 5 people added in Spotify's dashboard can use it, and only non-commercially. The owner needs Premium.
- The quota is small and shared by all of the owner's Spotify apps.

Unclear in Spotify's [developer terms](https://developer.spotify.com/terms), so not built:

- Whether a user may share their plays with visitors. The terms mention only showing them to that user.

The terms also limit passing Spotify content to third parties (IV.2.5). Looking up a picked title in MusicBrainz sends it the title and artist names, and the terms do not clearly allow or forbid that.
