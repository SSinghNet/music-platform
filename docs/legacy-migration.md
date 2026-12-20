# Legacy migration (planned)

A one-time import of data from music.ssingh.net, which is retired. Only its MySQL data matters. Its code, site, S3 images and other features are not carried over.

## When

Run once, after `music-central` and `music-metadata` are in production.

## How

`music-ssingh-migration` reads the MySQL database and publishes one message per album to the `legacy-albums` topic, separate from `releases`. Each message holds the album with its artist names, tags, lists, score, review and release date, so `music-central` needs no joins. `music-central` consumes it and resolves each album through `music-metadata` like any other item. Images are only ever sent as URLs, and `music-central` uses images from `music-metadata` instead.

## Source schema

From `models/models.js` in the old repo (Sequelize, MySQL in production). Each table also has `id`, `createdAt` and `updatedAt`.

| Table | Columns | Notes |
| --- | --- | --- |
| `albums` | `name`, `image`, `releaseDate`, `score`, `review` | `score` is a percentage and may be null, meaning not listened to. `review` is HTML. `releaseDate` is a date or null |
| `artists` | `name`, `image` | `name` is unique |
| `tags` | `name`, `color` | `name` is unique. These are the owner's genre tags |
| `lists` | `name`, `description`, `image` | |
| `Album_Artists` | `albumId`, `artistId` | |
| `Album_Tags` | `albumId`, `tagId` | |
| `Album_Lists` | `albumId`, `listId` | |

## What maps to what

- Album name, artist names and release date are used to find the release with `MatchRelease`, with the release date as `reference_date`.
- Score and review become the owner's review of the release.
- Lists become the owner's lists.
- Tags become the owner's tags in the shared tag set, with the owner as their source.
- Album and artist images are not needed.
- An album that does not match stays pending, is retried, and is then escalated to an admin, so its score and review are not lost.

## Open questions

- The exact message fields.
