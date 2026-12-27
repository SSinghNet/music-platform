# Legacy migration (planned)

A one-time import of data from music.ssingh.net, which is retired. Only its MySQL data matters. Its code, site, S3 images and other features are not carried over.

## When

Run once, after `music-central` and `music-metadata` are in production.

## How

`music-ssingh-migration` reads the MySQL database and publishes one message per album to the `legacy-albums` topic, separate from `releases`. Each message holds the album with its artist names, tags, score, review and release date, so `music-central` needs no joins. `music-central` consumes it and resolves each album through `music-metadata` like any other item. No images are sent.

## Source schema

From `models/models.js` in the old repo (Sequelize, MySQL in production). Each model table also has `id`, `createdAt` and `updatedAt`, and the link tables have `createdAt` and `updatedAt`. The owner confirmed `Album_Artists.createdAt` exists in the real database on 2026-12-20.

| Table | Columns | Notes |
| --- | --- | --- |
| `albums` | `name`, `image`, `releaseDate`, `score`, `review` | `score` is a percentage and may be null, meaning not listened to. `review` is HTML. `releaseDate` is a date or null |
| `artists` | `name`, `image` | `name` is unique |
| `tags` | `name`, `color` | `name` is unique. These are the owner's genre tags |
| `lists` | `name`, `description`, `image` | Not migrated |
| `Album_Artists` | `albumId`, `artistId` | |
| `Album_Tags` | `albumId`, `tagId` | |
| `Album_Lists` | `albumId`, `listId` | Not migrated |

## What maps to what

- Album name, artist names and release date are used to find the release with `MatchRelease`, with the release date as `reference_date`.
- Score and review become the owner's review of the release.
- Tags join the shared tag set as hand-added tags.
- Album and artist images are not needed.
- An album that does not match stays pending, is retried, and is then escalated to an admin, so its score and review are not lost.

## Message

One JSON message per row of `albums`, keyed by the album's old `id`. The key lets `music-central` ignore an album it has already imported, so the import can safely be run again after a failure.

```json
{
  "legacy_id": 412,
  "name": "Album Title",
  "artists": ["First Artist", "Second Artist"],
  "release_date": "2023-05-12",
  "score": 87,
  "review": "Review text",
  "tags": ["art rock"],
  "created_at": "2024-01-02T03:04:05Z",
  "updated_at": "2024-02-03T04:05:06Z"
}
```

| Field | From | Notes |
| --- | --- | --- |
| `legacy_id` | `albums.id` | Also the message key |
| `name` | `albums.name` | |
| `artists` | `artists.name` through `Album_Artists` | In the order the links were created, since the old schema stores no order |
| `release_date` | `albums.releaseDate` | `YYYY-MM-DD`, or null. Used as `reference_date` when matching |
| `score` | `albums.score` | 0 to 100, or null. 0 is sent as null, see the rules |
| `review` | `albums.review` | Converted from HTML to Markdown, or null |
| `tags` | `tags.name` through `Album_Tags` | |
| `created_at`, `updated_at` | `albums` | When the album was added and last changed, kept as the review's dates |

Album and artist images, tag colours and lists are not sent.

## Rules

- `music-ssingh-migration` converts each review from HTML to Markdown before publishing it, because reviews in `music-central` are Markdown.
- A score of 0 means not listened, as on the old site, whose check `score == ""` is true for 0 in JavaScript. The migration sends it as null.
- A review is created only when `score` is set. An album with a null score was not listened to, so it gets no review but keeps its tags.
- An album with review text but no score is escalated to the admin as a pending item, so the text is not lost.
- A tag or artist linked to no album is not carried over, because each message is built from an album.
