# OSRM Lua profile for trains

Find the shortest path between two points by train, with
[OSRM](http://project-osrm.org/). It also works for map matching.

This is a fork of [Railnova's profile](https://github.com/railnova/osrm-train-profile),
with an extra profile for TrainGuessr.

*Note:* travel times are far too optimistic. Red lights, stations and traffic
are not counted.

![screenshot of the demo](.screenshot.png)

## Profiles

- **`basic.lua`** — simple, and works quite well.
- **`freight.lua`** — for freight trains:
  - default speed 130 km/h;
  - avoids high-speed lines (or excludes them, with a flag);
  - can exclude lines without electricity;
  - only standard gauge (1435 mm).
- **`trainguessr.lua`** — used by TrainGuessr. It keeps more kinds of railway
  and more gauges, so more stations can be reached.

## Run

You need Docker and osmium (`osmium-tool` on Ubuntu).

```bash
make all      # download OSM data, filter it, build all three graphs
make serve    # serve the basic profile on port 5000
```

To serve another profile, use `make serve-trainguessr` or `make serve-freight`.

To build only one profile:

```bash
make output/trainguessr/filtered.osrm   # or basic, or freight
```

`make -n all` shows the commands without running them. Building needs a lot of
memory.

## Monthly build

`monthly-build.sh` downloads today's OSM data (36 GB for Europe, deleted once
filtered), builds the TrainGuessr graph and puts it in service. It checks some
routes first, and puts the old graph back if the service does not start.

```bash
OSRM_OUTPUT=/var/cache/osrm-train-profile/output OSRM_STACK=/opt/stacks/trainguessr ./monthly-build.sh
```

## Ideas for later

- Drive on the left even where OSM does not say so (if you know how, please get
  in touch!)
- Better turn rules
- Slower speeds in curves
- Time lost at red lights and stations

## Credits

Ideas taken from [an old Russian blog](https://web.archive.org/web/20170608052036/http://flexnst.ru/2015/11/20/osrm-railway-profile/)
and from [the OSRM car profile](https://github.com/Project-OSRM/osrm-backend/blob/master/profiles/car.lua).

## License

2-Clause BSD. See [LICENSE.md](LICENSE.md).
