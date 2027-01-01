# kevin-maps

Kevin Maps is a replacement for Google Maps, with a website and a mobile app. It is a
Flutter app for Android and the web, with a small Python server that you run at home. Your
server works out every search and every route, so no company learns where you go.

**What works so far:** the app opens on Kevin's sign-in screen and then on the map. You
can search for places and addresses around the middle of the map, and see one of them on
it, with buttons to call it, open its website or share it. A tap on a name on the map shows
that place, and holding a finger on any spot shows its address. On the website, a click does
both. All results of a search can show on the map, with a number each. A button shows
photos of Iowa from above, with the names on top. Directions show up to three
ways to get there by car, on foot or by bike. You can add up to eight stops in any
order, avoid tolls and highways, and see a list of all turns, also during a trip. For a time to
leave or to arrive, the app says when to go, and can set an alarm for it. It counts no
traffic for later. On Android, the app remembers where a drive ended, for two days and
only on the phone, and shows the way back to the car. Traffic jams show only on Iowa's freeways
and a few other highways, where the state has sensors. In Iowa and Minnesota they go
around closed roads. They also show crashes, roadwork, snow and ice on the way, as far as
the states tell. During a trip, the app looks again every five minutes. On Android, a trip
from where you are can guide you: it shows and says each turn, and finds a new route when
you leave the old one. In a car it also shows your speed, and the speed limit and the
lanes to take where the map knows them. Without a connection it follows the route on your phone. It finds
no new one, but goes on with another way from the directions when you turn onto it. The
map along these ways is on your phone too, until the trip ends, and so are the gas
stations, restaurants and restrooms near the first one. On the way you can search for gas,
food or anything else along the route, see how many minutes each stop adds, and add one
with a tap. On the phone you can also say it, or say "mute" or "stop". The app does those
two without asking Kevin. Ask Kevin takes a sentence like "coffee on the way home", typed
or, on the phone, spoken. Kevin only reads what you want, and the app finds the places and
the way itself. Your own server turns the sound into words, and nobody keeps it. "Take me
to the dentist" finds the address in Kevin Calendar and shows it. The trip starts only
after your tap. "When do I have to leave?" works out the time for your next event and can
set an alarm in the phone's clock app. "Is the library open?" shows the usual hours, where
OpenStreetMap has them. You can save places like home and work, encrypted on your own
server. The map shows where you are once you allow it, and starts at downtown Des Moines
until then. Your position stays on your phone, except in the searches and trips you ask
your own server for, and in what you share.

On Android, you can share a trip with others in your household until you arrive, or where you
are for an hour, a day or until you stop. They see it in the app or on the website. Outside
of a trip, the phone tells its place about every 15 minutes, also while the app is closed if
you allow that, and less often while it lies still. Your server keeps only the newest place,
in memory. It forgets a trip after 30 minutes without a new report, and any other place after
a day, or earlier when the sharing ends.

A trip that you start on your phone also shows on the car's screen with Android Auto: the
next turn, the map and the arrival time. You can also start one in the car, with a tap on a
saved place or a search, while the phone stays in your pocket. Cars [show such apps](https://developer.android.com/training/cars/testing)
only when they come from Google Play, and Kevin Maps is not there yet.

## Where the code goes

| Path | What |
| --- | --- |
| `app/` | The Flutter app, for Android and the web. The release APK is built unsigned, and `scripts/build-apk.sh` signs it |
| `server/kevinmaps/` | The Python service. `api/` answers the app, and `search/` writes and reads the search file |
| `server/mapbuild/` | The map build, which turns public map data into the files that the service reads. It has an image of its own, `kevin-maps-build` |
| `server/tests/` | The tests of both |
| `web/` | The image that serves the app's web build, built from the repo root |

The sign-in screen and the login come from the `sign_in` package of
[kevin-shared-login](https://github.com/kevin-the-llm/kevin-shared-login).

## Service settings

Every setting is an environment variable.

| Variable | Meaning |
| --- | --- |
| `KEVINMAPS_CHAT_URL` | LibreChat, to check logins. `https://`, or `http://` to a Service inside the cluster |
| `KEVINMAPS_OWNERS` | Whole email addresses allowed to use the app, comma-separated. Empty lets nobody in |
| `KEVINMAPS_EVERY_LOGIN` | Optional: `true` lets in everyone with a login at LibreChat, and ignores the list. Only for a LibreChat without sign-up, where you make each login yourself |
| `KEVINMAPS_CA_FILE` | Optional: a CA file for LibreChat, if its certificate is not public |
| `KEVINMAPS_SEARCH_FILE` | The search file, default `/data/search.sqlite`. A new one is used at the next search |
| `KEVINMAPS_MAP_FILE` | The map file, default `/data/map.sqlite`. A new one is used at the next request |
| `KEVINMAPS_SATELLITE_FILE` | The photos from above, default `/data/satellite/satellite.sqlite`. Without the file, the app has no button for them |
| `KEVINMAPS_ROUTES_URL` | [Valhalla](https://valhalla.github.io/valhalla/), for directions. `https://`, or `http://` to a Service inside the cluster. Without it there are no directions |
| `KEVINMAPS_TRAFFIC_URL` | Optional: the road news below, with the same rule. Without it, routes can use closed roads |
| `KEVINMAPS_STORE_KEY` | Optional: the key that encrypts saved places and recent searches. Make one with `python -m kevinmaps.store.crypto`. Without it the app can't save places or share trips |
| `KEVINMAPS_STORE_FILE` | Where they are, default `/store/places.sqlite`. The service must be able to write there |
| `KEVINMAPS_LIBRECHAT_EMAIL`, `KEVINMAPS_LIBRECHAT_PASSWORD` | Optional: a login of Kevin's own at LibreChat, for Ask Kevin. LibreChat needs a `maps-helper` entry without tools |
| `KEVINMAPS_VOICE_URL` | Optional: [kevin-server](https://github.com/kevin-the-llm/kevin-server)'s app address, which turns spoken sentences into words, with the same rule as `KEVINMAPS_ROUTES_URL`. Without it people can only type to Kevin |
| `KEVINMAPS_CALENDAR_URL` | Optional: [Kevin Calendar](https://github.com/kevin-the-llm/kevin-calendar)'s service, for "take me to the dentist", with the same rule as `KEVINMAPS_ROUTES_URL` |
| `KEVINMAPS_WEB_URL` | Optional: [kevin-server](https://github.com/kevin-the-llm/kevin-server)'s app address (0.3.42 or newer, with a web guard), with the same rule as `KEVINMAPS_ROUTES_URL`. The app can then look up opening hours that the map lacks. Only the name and town of a business on the map go to the web. It needs Kevin's login too |
| `KEVINMAPS_SERVICE_SECRET` | Optional: the secret that kevin-server shares with Kevin's other services. Kevin can then answer questions about a place in the chat |
| `KEVINMAPS_LOG_KEY` | Optional: the key that hides ids in the logs, so they match across restarts |
| `KEVINMAPS_HOST`, `KEVINMAPS_PORT` | Where the API listens, default `0.0.0.0` and 8080 |

`GET /v1/health` needs no login. `POST /v1/search` takes `text`, `latitude` and
`longitude`, and answers up to 10 results. The logs never hold a search, a place or a
position.

`POST /v1/places/at` tells what is at a spot of the map. It takes a `latitude`, a `longitude` and
the `name` that the map has written there, or an empty one. It answers the `place` with that
name, else the nearest address within 80 m, or null.

`POST /v1/routes` takes `stops`, a list of 2 to 10 positions with a `latitude` and a
`longitude`, and `mode`, which is `drive`, `walk` or `cycle`. By car, `avoid` can list `tolls`
and `highways`, which a route then uses only when there is no other way. It answers up to three routes
as Valhalla writes them, the best one first. Next to them, `events` has the closures, crashes
and roadwork on each route, `avoided` the closed roads that the routes go around, and
`knows_events` says whether the service has news about the roads at all.

`POST /v1/routes/events` tells what happens now on a route that somebody already drives. It
takes the `mode` and `steps`, all steps of the route with their `name`, `ref` and `geometry`,
and answers `events` and `knows_events`. For a traffic jam, `added_seconds` is how much longer
the trip takes, and `km_long` is how far the jam goes on after its first sensor.

`POST /v1/search/along` finds places near the rest of a trip. It takes `text`, `mode` and
`route`, a list of 2 to 1,000 positions that starts where the person is. It answers up to
three results in the order the trip reaches them. Their `distance_km` is the way along the
route, and `added_seconds` is how much longer the trip gets.

`GET /v1/places` answers a person's `saved` places and `recent` searches. `POST` calls change
them, and answer the same: `/v1/places/saved` and `/v1/places/recent` add a place in the
form that a search answers, `/v1/places/saved/remove` takes an `id`, and
`/v1/places/recent/clear` empties the list.

`GET /v1/people` answers the `id` and `name` of the others in the household who opened Kevin
Maps. `POST /v1/shared/trip` shows them a trip: it takes their ids in `with`, the person's
position, the `destination`, `seconds_left` and `km_left`. The app sends it again as the trip
goes on, and `POST /v1/shared/trip/stop` ends it. `GET /v1/shared` answers the `trips` that
others share with the person. A trip stops to show after 30 minutes without a new report.

`POST /v1/shared/place` shows them only the position, without a trip. It takes `with` and the
position, and `seconds_left` when the sharing has an end. Without a new report, the place stops
to show at that end, or after a day. `POST /v1/shared/place/stop` ends it, and `GET /v1/shared`
answers them as `places`. The service keeps only the newest report of each kind, in memory.
All of this needs `KEVINMAPS_STORE_KEY`, because the names are encrypted with the saved places.

`POST /v1/kevin/ask` takes a `sentence` and answers what it asks for: `do` is `find`,
`along`, `go`, `leave`, `open` or empty, with `what` to look for, where `to` go, and the
`mode`. The app does the rest, so Kevin sees only the sentence. `POST /v1/kevin/hear` takes a
recorded sentence, a .wav file of at most 20 seconds as base64 text in `sound`, and answers its
`text`. The speech program is at home too, and nobody keeps the sound.

`POST /v1/calendar/places` takes `words` and a position, and answers the person's coming
`events` with these words, or the next ones without words. Each has a place on the map: the
`title`, the `start` and the `place`. The service asks Kevin Calendar with the person's own login and keeps nothing.

`POST /v1/places/hours` takes the `name` and position of a place on the map, and looks its
opening hours up on the web. Kevin reads them out of the search results, and the service
checks that every time is in the result that he names. It answers `hours`, which is null
when no result says it, and the `url` of that result.

`POST /v1/service/place` is for [kevin-server](https://github.com/kevin-the-llm/kevin-server),
when somebody asks Kevin about an address or a business in the chat. It takes `text`, and
needs the headers `X-MCP-Secret` and `X-User-Email` in place of a login. It answers the
`place`, or null, the businesses `at_address`, a grocery store, gas station, restaurant and
park `nearby` when it is only a house, and `others` that the words can mean. Of several places
with the same name it takes the one nearest to the person's saved home. The home is not in the
answer, and no distance to it.

The map under `/v1/map/` needs no login either: its tiles, fonts and icons. The tiles are
public OpenStreetMap data, and the map view can't renew a login that ends during a trip.
So keep the server at home or behind your VPN.

The web image passes sign-in calls at `/kevin/api/auth/` to Kevin's chat server:

| Variable | Meaning |
| --- | --- |
| `KEVIN_CHAT_URL` | The chat server, default `http://librechat:3080`. The image doesn't start when that name can't be found |
| `KEVIN_INGRESS_NETWORK` | Where the ingress's requests come from, default `10.0.0.0/8`. Only from there is `X-Real-IP` believed, which keeps the limit on sign-in tries per person |

The image writes its nginx config at start, so `/etc/nginx/conf.d` must be writable.

## The monthly build

`python -m kevinmaps.traffic.fetcher` downloads closures, crashes, roadwork and winter roads for all of Iowa
every five minutes, and hands them to the service on port 8090, or on
`KEVINMAPS_TRAFFIC_PORT`. They are from the
[Iowa DOT](https://iowadot.gov/travel-tools/iowa-511/511-data-feeds), under CC BY 4.0. Run it
apart from the service, because it needs the internet and must never see a trip. A closed
road counts only when a route is on the road with that name and goes that way, because the
state's point is often at a crossing.

It also downloads how fast cars go at the state's road sensors, most of them on the freeways in and
between the cities. Where they go at less than 70 % of the speed that Valhalla expects, the route shows
slow traffic and takes longer, and another way can come first. A speed counts for 15 minutes.

The Iowa DOT also collects the news of other states, and the same program downloads it:

| State | Closed roads | Crashes and roadwork | Snow and ice |
| --- | --- | --- | --- |
| Iowa, Minnesota | Routes go around them | Yes | Yes |
| Nebraska | Shown as roadwork, because it can be only a ramp | Yes | Yes |
| South Dakota, Wisconsin, Illinois | No | No | Yes |
| Missouri | No: its news stopped in October 2025 | No | No |

A road that snow and ice make impassable counts as closed in every state of the last column.

`python -m mapbuild.monthly` makes the whole map of Iowa and its six neighbors, and the
[kevin-deploy](https://github.com/kevin-the-llm/kevin-deploy) chart runs it once a month:

1. It downloads the newest public data: the map from Protomaps, places and addresses from
   Overture, and roads, restrooms and charging stations from
   [Geofabrik](https://download.geofabrik.de).
2. It adds speed limits to Iowa's roads. OpenStreetMap has them for about one mile in
   eight. The [Iowa DOT](https://gis.iowadot.gov/agshost/rest/services/RAMS/Road_Network/FeatureServer/0)
   has nearly all of them, under CC BY 4.0. Each road without one gets the limit of the
   state's line that runs along it. The state also knows which roads are gravel, and trips
   count 40 mph there, even where 55 is allowed. The other states have only OpenStreetMap's.
3. It builds the map file, the search file and Valhalla's road data in a new folder,
   `/data/maps/<date>/`.
4. It tries 55 real searches and 5 real trips.
5. Only then `/data/current` points to the new folder. When any step fails, the old map
   stays in use. The map before the new one stays too.

`python -m mapbuild.serve_routes` runs Valhalla with the map in use, and ends when that
changes, so that it starts again with the new roads. It throws Valhalla's own log away,
because that would hold every trip.

| Variable | Meaning |
| --- | --- |
| `KEVINMAPS_DATA_FOLDER` | Where the maps are, default `/data` |
| `KEVINMAPS_BUILD_THREADS`, `KEVINMAPS_ROUTE_THREADS` | How many threads build the roads and work out the routes, default 4 |

To make one of the files by hand, see the next two parts.

## The search file

Places, addresses and towns come from [Overture Maps](https://overturemaps.org). The build writes
them to one SQLite file:

```sh
cd server
pip install -r requirements-build.txt
python -m mapbuild.build_search --places places.parquet --addresses addresses.parquet \
  --towns divisions.parquet --box=-96.65,40.36,-90.13,43.52 --output search.sqlite
python -m mapbuild.check_searches search.sqlite
```

Any app that shows this data has to credit it, as Overture's
[attribution page](https://docs.overturemaps.org/attribution/) says.

The last command above runs 55 real Iowa searches, and fails when fewer than 50 are found.
With Overture's data of 2026-12-16 it finds 53.

| Region | File | Build time | Memory for the build |
| --- | --- | --- | --- |
| Iowa and its six neighbors | 1.5 GB | 7 minutes | 3.7 GB |

## The map file

The map comes from [Protomaps](https://docs.protomaps.com/basemaps/downloads), which
publishes one file of the whole planet a day. The
[`pmtiles` program](https://docs.protomaps.com/pmtiles/cli) downloads only the region, and
the build turns that into a SQLite file:

```sh
pmtiles extract https://build.protomaps.com/20261229.pmtiles cutout.pmtiles --region=region.geojson
cd server
python -m mapbuild.build_map --cutout ../cutout.pmtiles --output map.sqlite
```

| Region | Download | File | Time |
| --- | --- | --- | --- |
| Iowa and its six neighbors | 2.6 GB | 3.1 GB | 1 minute |

Any map made from it has to credit OpenStreetMap.

## The photos from above

`python -m mapbuild.satellite` downloads photos of all of Iowa from the
[U.S. Geological Survey](https://imagery.nationalmap.gov/arcgis/rest/services/USGSNAIPImagery/ImageServer),
which are in the public domain. The newest are from 2023. One pixel is about 0.9 meters, so
you can see houses, driveways and cars.

It makes `/data/satellite/satellite.sqlite`. That takes more than a day, because it asks for 47,000
photos, four at a time. When it stops in the middle, the next run goes on from there. When the newest
photos are in use already, it ends at once, so it can run every week. Your server has all of them
before anybody looks, so nobody outside learns what you look at.

| Region | File | Time |
| --- | --- | --- |
| Iowa | 14 GB | 31 hours |

## How the map is drawn

The app draws the map with [MapLibre](https://maplibre.org). Its colors are in
`app/tool/map_style/colors.js`, and `npm ci && npm run build` in that folder writes the
style files in `app/assets/map/`. The website serves its own copy of MapLibre GL JS.
To see the map when you run the website from your computer, get that copy first with
`app/tool/fetch_map_library.sh`.

## What a pull request goes through

| Check | What it does | Required |
| --- | --- | --- |
| `server` | `scripts/test-server.sh`: the server's tests, in its own Python image | yes |
| `app` | `scripts/validate-app.sh`: the analyzer and the Dart tests | yes |
| `android` | `scripts/build-debug-apk.sh` | yes |
| `images` | `scripts/build-images.sh`, build only, and `scripts/test-map-build.sh` | yes |
| `qa-phone` | `scripts/qa-phone.sh`: uses the real app on a test phone, starts a trip there, and looks at the car's screen | yes |
| `qa-website` | `scripts/qa-website.sh`: uses the real website in Chrome | yes |
| `review / review` | Claude code review. Clean: the merge bot approves and turns on auto-merge | yes |
| `security-review / security-review` | Claude security review. Clean: the security bot approves | yes |
| `pr-title / pr-title` | The title is a Conventional Commit | no |
| `description / description` | The description has no project-thread line | no |

Both QA checks run the steps in `app/integration_test/qa_test.dart`. A pull
request that adds a screen adds a step for it there. Nothing starts the server
for them yet, so they go past sign-in with the demo.

Keep the job ids as they are, or the check names stop matching the rulesets in
`.github/rulesets/`.

The release bot's own pull requests skip every check. The rulesets let that bot
(app id 6191379), and no one else, merge without them. Only that bot can push to
its `release-please--` branches, so no one can slip code into such a merge.

## Releases

A `fix:` or `feat:` title that lands on main ships a release. release-please
opens a PR that bumps `VERSION` and writes `CHANGELOG.md`, and the release bot
merges it at once. The first release is 0.1.0. Then `release.yml`:

1. pushes `ghcr.io/kevin-the-llm/<repo>:<version>` and `<repo>-web:<version>`;
2. builds and signs `<repo>-<version>.apk` and `.aab`. Without the
   `ANDROID_SIGNING_*` secrets it makes no APK;
3. signs SLSA build provenance for all of them;
4. makes the GitHub release `v<version>`;
5. starts the Publish workflow in
   [fdroid](https://github.com/kevin-the-llm/fdroid).

F-Droid offers the app only once `fdroid` knows it: add the repo to
`source_repositories` in its `scripts/fetch-apks.sh`, and add a
`metadata/<application id>.yml`.

A release takes about 12 minutes. What merges in the meantime ships in the next
one. If it changes a workflow file, GitHub may refuse to create the release
that is running (HTTP 403), and the next push to `main` makes it instead.

The release workflows do nothing while `VERSION` is 0.0.0.

## License

Apache License 2.0. See [LICENSE](LICENSE).
