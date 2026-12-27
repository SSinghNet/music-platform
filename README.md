# music-platform

Parent repo for the music services. Each service is its own repo, included here as a git submodule. Shared infrastructure (Kafka) lives in `docker-compose.yml`.

| Service | What it does |
| --- | --- |
| [new-music-agg](https://github.com/SSinghNet/new-music-agg) | Scrapes new releases and publishes them to Kafka |
| [music-metadata](https://github.com/SSinghNet/music-metadata) | Looks up artists and releases over gRPC and HTTP |
| [music-central](https://github.com/SSinghNet/music-central) | Will own the catalog, reviews and lists. Not built yet |
| [music-contracts](https://github.com/SSinghNet/music-contracts) | gRPC contracts and generated Go code. Not a running service |

## Clone

```sh
git clone --recurse-submodules https://github.com/SSinghNet/music-platform
```

If you already cloned without submodules, run `git submodule update --init`.

## Run

```sh
docker compose up --build -d
curl -X POST 'localhost:8080/scrape?pages=1'
curl 'localhost:8081/v1/search?query=radiohead'
```

Releases go to the `releases` topic and job status to `scrape-jobs`. Metadata is served over HTTP on 8081 and gRPC on 9090.

To run a service outside Docker, start only Kafka. It listens on `localhost:9092` for the host and `kafka:19092` for other containers.

```sh
docker compose up -d --wait kafka
cd new-music-agg && go run ./cmd/server
```

## Work on a service

The parent records one commit per service. Commit and push inside the service first, then update the parent:

```sh
git add new-music-agg
git commit -m "Update new-music-agg"
git push
```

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
