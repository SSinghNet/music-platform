# Architecture

How the music services fit together. Parts marked planned do not exist yet. See `music-central.md` and `legacy-migration.md` for their design notes.

## Services

| Service | Status | Role |
| --- | --- | --- |
| `new-music-agg` | Built | Scrapes Bandcamp, NPR, Pitchfork, Stereogum, The Needle Drop and XXL. Publishes releases to Kafka |
| `music-metadata` | Built | Stateless lookup over MusicBrainz, ListenBrainz, Wikipedia and Cover Art Archive. gRPC and HTTP |
| `music-contracts` | Built | Protobuf contracts and generated Go code |
| `music-central` | Built | Consumes Kafka, resolves everything through `music-metadata`, owns the database and serves the REST API |
| `music-ssingh-migration` | Built, not run on the real data yet | One-time import of the retired music.ssingh.net MySQL data into Kafka |
| `music-web` | In progress. Browsing is built | Web app built to static files and served by Apache. Client of the `music-central` REST API |
| Mobile app | Planned | Client of the `music-central` REST API |

## Flow

```
daily cron (planned) ── POST /scrape?pages=N ──> new-music-agg ── releases ──────┐
                                                                       v
music-ssingh-migration ── legacy-albums ──────────────────> Kafka ──> music-central ──> Postgres
  (reads old MySQL once)                                               │   │
                                                                       │   └──> S3 (images)
                                        music-metadata <── gRPC ───────┘
                                        (MatchRelease, GetRelease, ...)
music-web, mobile app (planned) ── REST ──> music-central
```

## Principles

- `music-metadata` stores nothing. `music-central` owns all persisted data.
- `music-central` assigns its own IDs. MusicBrainz IDs are external references.
- Data about a release or artist comes from `music-metadata`. Scraped and migrated titles and artist names are only used to find the right release.
- Kafka messages carry no images.

## Kafka topics

| Topic | Producer | Status |
| --- | --- | --- |
| `releases` | `new-music-agg` | Built. One message per scraped release |
| `scrape-jobs` | `new-music-agg` | Built. Job status, with the result for each site |
| `legacy-albums` | `music-ssingh-migration` | Built. One message per old album |
