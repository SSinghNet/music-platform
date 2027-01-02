# Tasks

Work waiting to be done, in a suggested order. The `do-work` skill reads this file. Read `docs/architecture.md`, `docs/music-central.md` and `docs/legacy-migration.md` before starting any task here.

Statuses: **ready**, **waiting** (on another task or a date), **blocked** (on a decision or something outside the repos), **done**.

## 1. Track lookup in music-metadata

- Status: done, 2026-12-27, in `music-contracts` v0.3.0
- Repos: `music-contracts`, `music-metadata`
- What: an RPC that returns one track by MusicBrainz recording ID, with its title, artist credits, length and the releases it appears on. `music-central` treats tracks as releases, and a track match now returns only the album and the recording ID.
- Done when: the RPC and its HTTP route work live for a known recording, tests pass, `music-contracts` is tagged with a new minor version, and `music-metadata` uses it.

## 2. Edition covers in music-metadata

- Status: done, 2026-12-27
- Repos: `music-contracts` if a field changes, `music-metadata`
- What: when a release is looked up with an `edition_id`, return that edition's own Cover Art Archive cover if it has one, and fall back to the release group's cover. Each edition is its own release in `music-central`, so a deluxe edition must not get the original's cover.
- Done when: a live edition with its own cover returns it, one without falls back, and tests pass. Can share a contract version with task 1.

## 3. Recheck matching on fresh releases

- Status: waiting until the middle of January 2027, for more fresh releases
- Repos: none changed unless the check finds problems
- First check on 2026-12-29: all 8 releases published since 2026-12-20 matched correctly, but 8 is too few. 90% of 60 random releases that are not in the catalog matched. Two wrong matches were found, a soundtrack of another film and an EP in place of a DJ mix of the same title. Those, and three misses, are fixed in `music-metadata`, see ADR 4 there.
- What: scrape releases published since 2026-12-20, run each through `MatchRelease` and check the matches by hand, especially imperfect or oddly dated ones. On 2026-12-20, 88% of 200 unseen releases matched, with no wrong matches found. Fix misses only with general rules, never one-off fixes.
- Still missed, because MusicBrainz has a different title: "Ow 8" is "Ow ∞" and "SOTC II" is "Standing on the Corner II".
- Done when: the match rate and any wrong matches are reported, and any fixes are pushed with tests.

## 4. Define the music-central API

- Status: done, 2026-12-27, in `music-contracts` v0.4.0
- Repos: `music-contracts`
- What: write the REST API draft in `docs/music-central.md` as proto with grpc-gateway, producing an OpenAPI description for the web and mobile apps.
- Done when: `buf lint` passes, generated code and OpenAPI are committed, and `music-contracts` is tagged.

## 5. Build music-central

- Status: done, 2026-12-27
- Repos: `music-central`, created on 2026-12-27
- Parts, each a separate piece of work:
  1. Done. Service skeleton, Postgres in `docker-compose.yml`, schema and migrations
  2. Done. Kafka consumers for `releases` and `legacy-albums`, resolution through `music-metadata`, pending items with 3 retries 5 minutes apart, then escalation
  3. Done. Covers and artist photos copied into S3, with retries and the shown-cover flag
  4. Done. Accounts, profile pictures, JWT login and the admin account
  5. Done. Public catalog, reviews, lists, charts and the new music page
  6. Done. Admin endpoints, including covers
- Done when: each part runs locally with tests, and the docs are updated with anything decided while building.

## 6. Build music-ssingh-migration

- Status: trial run on a copy of the old data done on 2026-12-27. Waiting on the production run
- Repos: `music-ssingh-migration`
- Trial result: 280 of 290 albums matched on their own, in about 80 minutes. Their scores, review dates and tags were all kept. Publishing twice added nothing. One matched the wrong release, an EP with the same title and artist as the album, because its old date was a placeholder.
- Of the 10 that did not match, 8 were resolved by hand through the admin API. One of them failed because of how its accent was stored, which is fixed in `music-metadata`. The other 2 were not found in MusicBrainz.
- Second trial, on the local platform on 2026-12-27: 289 of 290 albums imported, 8 of them resolved and 1 rematched by hand. The score, dates, review text and tags of each were compared with the old data and are the same. The missing album is not in MusicBrainz.
- After the production run, rematch the wrong one and resolve the pending ones. The owner has the list, which is kept out of the repos with the rest of the old data.
- What: read the old MySQL database and publish one `legacy-albums` message per album, as described in `docs/legacy-migration.md`.
- Done when: it has run against production. That happens once, only after `music-central` and `music-metadata` are in production, and only when the owner says so.

## 7. Daily scrape cron

- Status: waiting only on the server. The timer is in `deploy/scrape`. Turn it on as described in `docs/hosting.md`
- What: call `POST /scrape?pages=1` on `new-music-agg` once a day.

## 8. Show what a user is playing on Spotify

- Status: done, 2026-12-27, in `music-contracts` v0.6.0. Checked with a real Spotify account. Sharing plays with visitors is left out, because Spotify's terms are unclear on it.
- Repos: `music-contracts`, `music-central`
- What: link and unlink Spotify, show what is playing now and recent plays without storing them, and let the user mark a release as listened to. See `docs/music-central.md`.

## 9. Match editions of albums with the same title

- Status: done, 2026-12-27
- Repos: `music-metadata`
- What: "Weezer (Deluxe Edition)", dated March 2004, matched the 2001 album instead of the 1994 one. When several releases tie, the matcher picks the closest date before it checks which of them has the named edition. Prefer a tied release that has it.
- Done when: a tie is settled by the edition when only one release has it, tests pass, and ADR 4 or 5 in `music-metadata` is updated.

## 10. Tag the artist photo contract

- Status: done, 2026-12-27
- Repos: `music-contracts`, `music-metadata`, `music-central`
- What: tag `music-contracts` v0.7.0, and use it in `music-metadata` and `music-central` in place of the untagged commit they use now.
- Done when: both services build and pass their tests with v0.7.0.

## 11. Choose image storage

- Status: AWS S3 chosen by the owner on 2026-12-29. Waiting until the bucket is created, see `docs/hosting.md`
- What: create the bucket and set the image variables listed in the `music-central` README.

## 12. Fix the backend audit findings

- Status: done, 2026-12-27, in `music-contracts` v0.8.0
- Repos: all
- What: keep imports going after an outage, let admin lookups go before imports, report scrape results per site, add the release state and username calls the web app needs, update old libraries, and check for updates weekly.
- Done when: the branches are merged, `music-contracts` is tagged v0.8.0, and `music-central` uses that tag.

## 13. Fill the API gaps for the web app

- Status: done, 2026-12-27, in `music-contracts` v0.9.0
- Repos: `music-contracts`, `music-central`
- What: list the artists in the catalog, list the sources and special labels to filter new music by, and return totals with every paged list.
- Done when: the branches are merged, `music-contracts` is tagged v0.9.0, and `music-central` uses that tag.

## 14. Web app: browsing

- Status: done, 2026-12-27, in `music-contracts` v0.10.0
- Repos: `music-web`, `music-contracts`, `music-central`
- What: new music, releases, artists, tags and search, without signing in. Built to static files, because the production host is Apache. The pages are deliberately undesigned: shared components take every visual value from one file of variables. Adds a call for one tag to the API.
- Done when: the branches are merged, `music-contracts` is tagged v0.10.0 and used by `music-central` and `music-web`, and the app runs in Docker Compose.

## 15. Web app: signing in

- Status: done
- Repos: `music-contracts` and `music-central`, then `music-web`
- What: `music-central` sets the refresh token as an `HttpOnly` cookie, and the page keeps the access token in memory. Then sign-in, reviews, lists, listened, profiles, charts and Spotify.

## 16. Web app: admin

- Status: done
- Repos: `music-contracts` and `music-central`, then `music-web`
- What: pages under `/admin` for pending items, matching, covers, tags, users and scrape jobs. MusicBrainz searches take 10 to 30 seconds or fail when it is busy, so they need clear loading and retry states.

## 17. Close the remaining API gaps

- Status: done, 2026-12-27, in `music-contracts` v0.12.0 and v0.13.0
- Repos: `music-contracts`, `music-central`, then `music-web`
- What: admin user search and moderation, artist editing, deleting releases, track editing, pending search with bulk dismiss and restore, tag sorting, covers on lists, profile counts and managing your own sessions. Then use them in the pages.

## 18. Shared components on Bits UI

- Status: done, 2026-12-27
- Repos: `music-web`
- What: use Bits UI inside the shared components, still unstyled, and show every component in every state on `/components` for styling.

## 19. Audit all services and the web app

- Status: done, 2026-12-27
- Repos: all
- What: look for bugs, security problems, slow calls and accessibility problems, and fix them. Admin searches took 3 to 4 seconds on 2026-12-27.
- Done when: every finding is fixed or listed here with the reason it was left.
- Fixed: see the "Fix the audit findings" pull requests of `music-central`, `music-metadata`, `new-music-agg` and `music-web`. What was left is in tasks 21 to 23.

## 20. Statistics, year in review, follows, activity and export

- Status: done, 2026-12-27, in `music-contracts` v0.13.0
- Repos: `music-contracts`, `music-central`, `music-web`
- What: statistics for each user, a year in review, following users, a feed of what they review and list, and a CSV export of your own data. Listened marks stay private.
- Later: the owner had the export removed on 2026-12-29. `ExportMyData` stays in `music-contracts`, because published packages get no breaking changes, and answers 501.
- Later: the owner had the feed removed on 2026-12-30. `ListFeed` stays in `music-contracts` for the same reason, and answers 501.
- Later: the owner had following users removed on 2026-12-31. The five calls for it stay in `music-contracts` and answer 501, and the two counts of a profile are always 0. The `follows` table stays, unused. See ADR 12 in `music-central`.

## 21. Prepare the platform for a server

- Status: waiting on the AWS account and server. The plan is in `docs/hosting.md`
- Repos: this one, `music-central`
- Done on 2026-12-29: limits on wrong guesses of the current password and on uploads (ADR 14 in `music-central`), memory limits and `GOMEMLIMIT` for the services, and a health check for `music-central` in Docker Compose.
- Done on 2026-12-30: the production Compose file with HTTPS at `musicapi.ssingh.net`, a limit on failed logins by address (ADR 17 in `music-central`), and a key for the image bucket in the AWS template.
- What is left: turn on the nightly backups once the server and AWS account exist. The scripts and the AWS template are written and tested locally, not on AWS.

## 22. Smaller cover sizes

- Status: done, 2026-12-29, in `music-contracts` v0.19.0. Tabled on 2026-12-28, and taken up again by the owner after an audit found covers to be the main cause of slow pages
- Repos: `music-central`, `music-contracts`, `music-web`
- What: covers are stored once, at most 1200 pixels wide, but lists show them small. The first screen of releases loads about 2.5 MB of images. Store or make a small size too. ADR 6 in `music-central` chose one size, so change it first.
- Result: a second copy of at most 640 pixels, see ADR 15 in `music-central`. Artist photos still have one size, about 210 KB each for the first 25.

## 23. Artist fields back to automatic, and compilations

- Status: done, 2026-12-28
- Repos: `music-contracts`, `music-central`, `music-web`, `new-music-agg`
- What: let admins hand an artist field that was edited by hand back to `music-metadata`, and publish Pitchfork compilations, which list no artist, as "Various Artists". The owner chose both on 2026-12-28, and chose to keep ending a session at once when a refresh token is used twice.

## 24. A list of releases to listen to

- Status: done, 2026-12-28
- Repos: `music-contracts`, `music-central`, `music-web`
- What: a private list of releases to listen to, asked for by the owner on 2026-12-28. Releases are added and removed on their page, and listed at `/to-listen`, which has led to `/library/to-listen` since task 37.

## 25. Page numbers, artist types and photo credits in lists

- Status: done, 2026-12-28, in `music-contracts` v0.18.0
- Repos: `music-contracts`, `music-central`, `music-web`
- What: close three API gaps the design turned up. Lists can go straight to a page number or the last page, artists say whether they are a person or a group so the page can say "Born" or "Formed", and artists in lists carry the credit of their photo.
- Done when: the branches are merged, `music-contracts` is tagged v0.18.0 and used by both others, and the existing artists have been looked up again for their type.

## 26. Fix the review findings of v0.18.0

- Status: done, 2026-12-28
- Repos: `music-central`, `music-web`
- What: page numbers can be typed on phones, and listened releases, a user's lists, sessions and the reviews of a release go straight to a page too. `music-central` keeps links from lookups only if they are http or https.
- Left as it is: a migration that queues every artist for a new lookup puts them ahead of new artists until the queue is empty. It happens once for each such migration.
- Still to check: typing a page number on a real iPhone. It was wrong in the engine of Safari and is fixed, see task 33.

## 27. Record labels

- Status: done, 2026-12-29. Parts 1 to 3 are in `music-contracts` v0.20.0. Part 4, and renaming and merging labels, are in v0.21.0. See ADR 16 in `music-central`
- Repos: `music-contracts`, `music-central`, `music-web`. `music-metadata` only for label details
- What: show the record label of a release, and add a section for labels like the one for artists, with a page for each label and its releases.
- What is there already: `music-metadata` returns the labels of an edition, with their MusicBrainz ID, name and catalog number. `music-central` does not store them. In a sample of 16 releases in the catalog on 2026-12-29, 15 had at least one label.
- Suggested parts, each useful alone:
  1. Store and show. Tables for labels and the labels of a release, saved with the release. The release page names them, with links. A background pass looks up the existing releases again, slowly, because MusicBrainz allows about one request a second.
  2. The section. `/labels` lists labels by name or number of releases, `/labels/{id}` shows a label's releases with the same filters and sorting as an artist, and search finds labels.
  3. Admin. Correct the labels of a release, and keep that correction when metadata is fetched again.
  4. Later, if wanted. Country, years, links and parent label from MusicBrainz, which needs a new lookup in `music-metadata`, and top labels in statistics.
- Watch out for:
  - Labels belong to a pressing, not an album. `music-metadata` picks one pressing, which can be a regional one. For OK Computer it is the Japanese one (ADR 2 there), so its label may not be the expected one.
  - A release can have several labels, and can list one label more than once with different catalog numbers.
  - MusicBrainz can have placeholder entries for releases without a label. Leave those out.
  - New music already has a "Label" filter, for marks such as Best New Album. Call these "record labels" in the API, and rename that filter to "Highlights" in the app so the two are not confused.
- Decided by the owner on 2026-12-29:
  - Show every label of a release, each once.
  - A sublabel is its own label, not grouped under its parent.
  - Labels goes in the main menu next to Artists and Tags.
  - Catalog numbers are not shown.
  - The "Label" filter of new music becomes "Highlights".
- Done when: the chosen parts are merged, the existing releases have been looked up again, and the docs describe them.

## 28. Accessibility and speed of the web app

- Status: done, 2026-12-29
- Repos: `music-web`
- What: fix what an audit against WCAG 2.2 A and AA found, and make pages show sooner: release headers from the card, loading on hover, buttons that change at once, new music groups that keep their place, marks alongside the release, and the Markdown code only with a review.
- Checked in Firefox and the engine of Safari on 2026-12-30, see task 33, which lists what is still to check.

## 29. Steady loading, navigation and label descriptions

- Status: done, 2026-12-29
- Repos: `music-contracts` (v0.22.0), `music-metadata`, `music-central`, `music-web`
- What: placeholders in the shape of the content so nothing moves while a page loads, one row of tabs for your own pages, which the Library of task 37 replaced, links to each kind of search result, and a description from Wikipedia on label pages.
- Limits: a label without a Wikidata link in MusicBrainz has no description. On 2026-12-29 that was 232 of 454 labels.
- Checked in Firefox and the engine of Safari on 2026-12-30, see task 33, which lists what is still to check.

## 30. Background queues on the admin page

- Status: done, 2026-12-30, in `music-contracts` v0.23.0
- Repos: `music-contracts`, `music-central`, `music-web`
- What: the admin page shows what is done, waiting and retrying for artist details, labels of releases, label details, covers, small covers and artist photos, and when the next try is.
- Later: small covers and artist photos that fail for good counted as done at first. Since task 31 they are shown as failed.

## 31. Failures and retries of background work

- Status: done, 2026-12-30, in `music-contracts` v0.24.0. See ADR 18 in `music-central`
- Repos: `music-contracts`, `music-central`, `music-web`
- What: the admin page counts what failed for good in each background queue, lists it with the error, and can try one or all of it again. A lookup of something MusicBrainz does not have stops instead of repeating every hour. Retries of covers and artist photos ask for the address again. Albums saved while Wikipedia or ListenBrainz was unavailable are completed later.
- Limits: albums saved incomplete before this cannot be recognised, because they look the same as albums that have no description or listening counts. An admin can fill them in with the metadata comparison.

## 32. XXL and its robots.txt

- Status: done. The owner decided on 2026-12-30 to keep XXL as it is
- Repos: `new-music-agg`
- What: the `robots.txt` of XXL disallows `/rest/*` for every crawler, checked on 2026-12-30. The XXL scraper reads its list of songs from an address under `/rest/`.

## 33. Safari and Firefox

- Status: waiting on the owner's devices. The automatic checks are done, 2026-12-30
- Repos: `music-web`
- What passed: 208 of 208 browser tests in Firefox, and 205 of 208 in WebKit, the engine of Safari, on a desktop. The phone tests also pass in WebKit as an iPhone, except one that expects Tab to reach links. The automatic accessibility checks and `/components` were left out of the desktop runs.
- The 3 that fail in WebKit on a desktop: Tab does not reach links there, undo after Bold does not work in the test, and a menu is 0.08 pixels wider than the test allows.
- Fixed: closing a dialog lost the place in the page, because Safari does not focus a clicked button (ADR 6 in `music-web`). A tapped page number was added to instead of replaced.
- CI now runs the phone tests and some dialog tests in WebKit as an iPhone.
- Still to check, by the owner: a real iPhone, Cmd+Z after Bold and moving with Tab in the real Safari, and a screen reader.

## 34. Load test

- Status: not finished. The fixes in `music-central` and `music-metadata` are released and measured, 2026-12-30. The rest needs the owner or the server
- Repos: `music-central`, `music-metadata`, `music-web`
- What: scrape many pages, load the API while they are imported, and fix what is too slow or fails. Everything ran on the owner's Mac, so the numbers compare versions and say little about a server.
- Scrape on 2026-12-30: 10 pages of each site published 3,065 releases without errors.
- Requests a second, with a mix of pages, searches, covers and files, while the import ran. The catalog had about 760 releases before the fixes and 1,350 after them, so the second run had more to search.

  | Requests at a time | Through the web app, before | After | API directly, before | After |
  | --- | --- | --- | --- | --- |
  | 1 | 117 | 124 | 144 | 161 |
  | 5 | 344 | 371 | 440 | 471 |
  | 20 | 727 | 808 | 824 | 953 |
  | 50 | 763 | 819 | 927 | 970 |
  | 100 | 774 | 844 | 886 | 936 |

- With 100 at a time through the web app, half took less than 106 ms instead of 116 ms, and 95% less than 379 ms instead of 434 ms. Postgres used about 4.3 processor cores instead of 4.9. Each is one run of 12 seconds.
- Past about 20 at a time, answers mostly took longer and few more were given. Before the fixes, 700 at a time still gave 786 a second, but 95% took up to 2.7 s. No container ran out of memory.
- Fixed in `music-central`:
  - Lookups by ID reuse their query plans, on their own connections. Up to 24 connections are used instead of 16, and all 24 were used in the test. See ADR 19 there. With 50,000 releases, lists and searches take most of the time, and the gain was too small to measure.
  - After the match, a release that is already saved is not fetched again. See ADR 3 there.
- Fixed in `music-metadata`:
  - Requests are timed to the budget that all clients of MusicBrainz share. See ADR 10 there.
  - Live albums, numbered albums such as "(LP4)" and shared albums credited to one artist are matched. See ADR 4 there.
  - Artist photos over 20 MB are replaced by a scaled copy. See ADR 7 there.
- Import speed:

  | | Before, 16:45 to 18:10 UTC | Only `music-central` fixed, 18:16 to 18:36 | Both fixed, 18:37 to 19:13 |
  | --- | --- | --- | --- |
  | New releases an hour | 214 | 258 | 276 |
  | Half came sooner after the last one than | 14.0 s | 12.2 s | 10.1 s |
  | 95% came sooner than | 36 s | 24 s | 25 s |

  The load on MusicBrainz changes over the day, and other work ran on the Mac in the first period, so not all of the gain comes from the fixes. In the last period, 183 messages were read in 36 minutes, about 306 an hour, and 41 retries were done as well.
- MusicBrainz refused 409 of 1,269 requests after the fixes, 32%. Before, it was about 60%, estimated from the size of the packets.
  - 366 refusals named the limit `global`, which all clients share. 43 named `search`, which is shared too. Neither means that we send too many. See ADR 10 there.
- ADR 10 also has losses. In its simulation, an import with pauses is up to about a sixth slower when the shared budget lasts about 1.2 seconds or more. One lookup alone can wait up to 15 seconds instead of 11.
- Queue delays after the fixes: up to 30 artist details waited, the oldest for about 5 and a half minutes, while the 41 retries were done. Covers waited up to 20 seconds and label details up to 58. Release details, labels of releases and small covers did not wait.
- Restarts: no message was lost. While `music-metadata` restarted, 41 messages could not be looked up. They became pending items, due again after 5 minutes, without using up a retry. See ADR 3 in `music-central`.
- Connections:
  - The Apache of the `web` container opened a new connection to the API for every call, about 23,170 for 23,148 calls, because of `disablereuse=on`. After the test, up to 9,144 closed connections were still held in the `central` container. Fixed on 2026-12-30: Apache now reuses its connections. See ADR 7 in `music-web`.
  - The local S3 server, versitygw, answers with `Connection: close`, so every cover opens a new one: about 8,000 for 7,959 covers.
  - Neither container is used in production. How Caddy and AWS S3 behave there was not measured.
  - `music-central` opened about 40 connections in all during that minute, so its S3 client was not a problem. An import with many covers at the same time was not tested.
  - The Mac held at most 6,372 closed connections in the test. Earlier that day it held about 20,000 and ran out of ports. Those went to random local ports, not to our services. Test servers use such ports, but the program was not identified.
- What remains:
  - Try the pending releases again that the new rules should match, by the owner in the admin dashboard: "The Montreux Years", "VOLUMES: ONE", "American Football (LP4)", "CIANI/ORKEST", "Deuce" and "Starr Girl".
  - Follow up the other releases on the Pending page. On 2026-12-31 it listed 179 releases without a match, the six above among them, and 63 without a cover.
  - The capacity of the real server. Nothing was measured there, so repeat the load test on it before relying on any of these numbers.
  - An alarm for the burst capacity of the Lightsail server. When it is used up, the server gets much slower, and long imports could use it up.

## 35. MusicBrainz search by type, and all reviews

- Status: done, 2026-12-30, in `music-contracts` v0.25.0
- Repos: `music-contracts`, `music-metadata`, `music-central`, `music-web`
- What: the MusicBrainz searches of the admin pages have a choice of type: albums, EPs, singles, tracks or artists. Where a release is picked, artists are left out. A new Reviews tab lists the reviews of all users and searches them.
- Without a type, the search finds releases and artists, but no tracks. A pending item that was scraped as a track starts with a search for tracks.
- A search for tracks looks for each word in the title and the artist. It lists each track's own title, not its album's, with the ID and cover of one release it is on.
- The search of reviews looks at the release and the reviewer, not at the text of the review. Reviews of disabled users are listed too.
- Later, 2026-12-30: the search for albums, EPs and singles looks at the artist as well as the title. See ADR 11 in `music-metadata`.

## 36. Public Reviews page

- Status: done, 2026-12-30, in `music-contracts` v0.26.0
- Repos: `music-contracts`, `music-central`, `music-web`
- What: `/reviews` lists the reviews of all users, newest first, for visitors too. It is in the main menu. The Reviews tab of the admin pages stays.
- The page follows the public reviews of releases and users, so scores without text and reviews of disabled users are listed too. The owner chose on 2026-12-30 to keep listing scores without text.
- A review page now belongs to Reviews in the menu and the breadcrumb, not to Releases.

## 37. Library, charts of everyone, a switch for admin options, and no feed

- Status: done, 2026-12-30, in `music-contracts` v0.27.0
- Repos: `music-contracts`, `music-central`, `music-web`
- What: four changes the owner asked for on 2026-12-30.
- Library: a section in the main menu for what belongs to the signed-in person, with To listen, Listened, Reviews, Lists, Stats and Spotify under `/library`. `/to-listen`, `/listened` and `/spotify` lead there and keep their query strings. These pages left the account menu, which has Profile, Settings, Admin and Sign out. The Spotify callback stays at `/callback`.
- Charts: `/charts` ranks the releases of one year by the average score of everyone, for visitors too. The rules are in `docs/music-central.md`. The charts on profiles stay. Since 2026-12-31 `/charts` opens on the current year, even if nothing in it has a score yet. The charts on profiles open on the newest year with an entry.
- Switch: an admin can hide the admin options with a button in the header. The browser remembers it. It changes only what is shown: the pages under `/admin` still open by their address.
- Feed: removed, see task 20. `/feed` shows the page for an unknown address.
- Following users: removed on 2026-12-31, see task 20. `/users/{username}/followers` and `/users/{username}/following` show the page for an unknown address.
- Menu: since 2026-12-31 the order is New music, Charts, Reviews and Library, then a line, then Releases, Artists, Labels and Tags. Visitors do not see Library.
- The main menu scrolls sideways where its items do not fit, and fades out on the side that has more.

## 38. Audit of the whole platform

- Status: waiting, paused by the owner on 2027-01-01. To go on, say "continue the audit"
- Repos: all
- What: security, backend, performance, infrastructure, web app, design and code organization, each reviewed on its own, with fixes that a second person checks. The detailed notes are kept out of the repos, in `.audit/` on the owner's Mac. Start with `.audit/HANDOFF.md`.
- Done: 14 of 24 areas are reviewed and 89 findings are fixed and merged. Among them: imports go on after an outage, old reviews are not lost when a release is deleted, tag changes by the admin stay, an artist whose name is only similar needs proof, and old pages of XXL and The Needle Drop can be read.
- Left, in this order:
  1. Review and merge the open pull requests: `music-central` 47, 43, 49 and 51, `music-web` 47, 45 and 46, `music-metadata` 21, `new-music-agg` 12, and 42 in this repo. `music-web` 46 waits until `music-central` 51 runs.
  2. Finish `docs/hosting.md`: updating, going back to an older version, and recovery on a new server. The branch `audit/hosting-docs` has the steps to set up a server.
  3. Update the pointers and the local stack.
  4. Fix the remaining small findings, and do the small refactors.
  5. Review the other areas: the rest of backups and failures, tests, API and database speed, web app speed, long running, correctness of the web app, accessibility, looks, use, and docs.
  6. A second round over everything that changed, with new eyes on sign-in, untrusted input, imports and the state of the web app.
  7. Protect the `main` branches on GitHub, and turn on Dependabot alerts.
- Done when: a round finds nothing new of medium weight or more, all checks pass, and the final report is given.

## 39. Backfill old roundups from every source

- Status: blocked on decisions of the owner
- Repos: `new-music-agg`, maybe `music-central`
- What: the published site should have the old roundups of every source. One scrape reads at most 50 pages, and always all sources. That reaches back to roughly 2014 to 2022, depending on the source (estimates), and to July 2024 for The Needle Drop. NPR's feed has only its newest 300 entries, back to March 2025, and loses about one a week.
- Fifty pages are very roughly 10,000 releases, which take about a day and a half to import.
- To decide:
  - May a scrape read one source, and start at a chosen page? Then it can go past 50 pages and go on after a stop. It changes ADR 8 in `new-music-agg`.
  - Five stored releases got a new ID from the scraper. Update them first, or a deep scrape shows the same source twice for four of them and imports one again.
  - Run 9 pages soon, to get 17 NPR albums before they drop out of the feed? It reads the other sources too and adds their releases.

## 40. Before the real import of the old site

- Status: waiting on the second round of task 38
- Repos: `music-ssingh-migration`, `music-central`
- What: the problems found so far that could lose reviews are fixed. Before the run in task 6:
  1. Check the import again with new eyes, in the second round of task 38.
  2. Count the old albums without a release date. In tests with the stored albums, none with a date lost its match through the new artist rule, and about 1 in 100 without one did. Those wait on the Pending page with their score and review.
  3. Back up the database.
