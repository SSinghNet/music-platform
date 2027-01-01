# music-platform

Parent repo for the music services. Each service is its own repo, included here as a git submodule. Shared infrastructure (Kafka, Postgres and S3-compatible image storage) lives in `docker-compose.yml`.

| Service | What it does |
| --- | --- |
| [new-music-agg](https://github.com/SSinghNet/new-music-agg) | Scrapes new releases and publishes them to Kafka |
| [music-metadata](https://github.com/SSinghNet/music-metadata) | Looks up artists and releases over gRPC and HTTP |
| [music-central](https://github.com/SSinghNet/music-central) | Owns the catalog, reviews and lists, and serves the REST API |
| [music-web](https://github.com/SSinghNet/music-web) | Web app, built to static files and served by Apache |
| [music-ssingh-migration](https://github.com/SSinghNet/music-ssingh-migration) | One-time import of the old site's albums into Kafka. Run by hand, not part of Docker Compose |
| [music-contracts](https://github.com/SSinghNet/music-contracts) | gRPC contracts and generated Go code. Not a running service |

## Clone

```sh
git clone --recurse-submodules https://github.com/SSinghNet/music-platform
```

If you already cloned without submodules, run `git submodule update --init`.

## Run

```sh
ADMIN_USERNAME=admin ADMIN_PASSWORD=choose-a-password docker compose up --build -d
curl -X POST 'localhost:8080/scrape?pages=1'
curl 'localhost:8081/v1/search?query=radiohead'
curl 'localhost:8082/v1/new-music'
```

The web app is on http://localhost:8000. Set `ADMIN_USERNAME` and `ADMIN_PASSWORD` in `.env` before the first start to get an account. For Spotify, use http://127.0.0.1:8000, the address Spotify returns to.

Releases go to the `releases` topic and job status to `scrape-jobs`. Metadata is served over HTTP on 8081 and gRPC on 9090. `music-central` turns the releases into catalog entries, a few a minute because of MusicBrainz limits, and serves them over HTTP on 8082 and gRPC on 9091. One page of releases takes about an hour. The admin account is created only if it does not exist yet.

Covers, artist photos and profile pictures are copied to a local S3 server on 7070. The ports are open only to this computer. To use the API from another device, also change the port bindings in `docker-compose.yml`, and set `IMAGES_URL` and `S3_UPLOAD_ENDPOINT` to addresses that device can reach.

To show Spotify plays, put `SPOTIFY_CLIENT_ID`, `SPOTIFY_CLIENT_SECRET` and `SPOTIFY_REDIRECT_URI` in a `.env` file next to `docker-compose.yml`. Git ignores it.

Set `LEGACY_REVIEWER` to the username that owns the reviews from the old site before importing them. The passwords and secrets in `docker-compose.yml` are for local use only.

For the planned server, use the production Compose file described in `docs/hosting.md`. On any other server, make only `web` reachable from outside. The scraper, `music-metadata`, Kafka, Postgres and the gRPC ports have no sign-in or use the local passwords, so keep them on this computer's address. Set your own `JWT_SECRET`, `POSTGRES_PASSWORD` (letters and digits, because it goes into an address), `S3_ACCESS_KEY_ID` and `S3_SECRET_ACCESS_KEY` in `.env`, and set `INSECURE_COOKIES=false`. `music-central` then refuses to start with the public `JWT_SECRET`. Set `TRUSTED_PROXIES=2` when an HTTPS proxy is in front of `web`, or all visitors share one limit on failed logins. If the web app is served from another address than the API, set `WEB_ORIGIN` to the web app's.

Every container has a memory limit in `docker-compose.yml`, about 2.8 GB in total. `central` needs the most when it converts a large image. Three images of 25 million pixels took it to about 620 MB on 2026-12-29. If you change a limit of a Go service, change its `GOMEMLIMIT` too, and keep it lower.

To run a service outside Docker, start only Kafka. It listens on `localhost:9092` for the host and `kafka:19092` for other containers.

```sh
docker compose up -d --wait kafka
cd new-music-agg && go run ./cmd/server
```

## Work on a service

Changes reach `main` through a pull request, in every service and here. The parent records one commit per service. Merge the service's pull request first, then update the parent with a pull request of its own:

```sh
git -C new-music-agg switch main
git -C new-music-agg pull
git switch -c update-new-music-agg
git add new-music-agg
git commit -m "Update new-music-agg"
git push -u origin update-new-music-agg
gh pr create --fill
```

CI fails if a service points to a commit that is not on its `main`.

`git submodule update` checks out the recorded commit with no branch, so run `git switch main` inside a service before editing it.

To pull the latest `main` of every service:

```sh
git submodule update --remote --merge
```

## Add a service

```sh
git submodule add -b main https://github.com/SSinghNet/<service> <service>
```

Then add it to `docker-compose.yml` with `build: ./<service>` and `KAFKA_BROKERS: kafka:19092`.
