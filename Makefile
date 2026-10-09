.PRECIOUS: world/%.osm.pbf filtered/%.osm.pbf

# List all the source countries we need
WANTED_COUNTRIES := $(shell grep -v "^\#" countries.wanted)

# Transform "belgium" to "world/belgium-latest.osm.pbf"
COUNTRIES_PBF := $(addsuffix -latest.osm.pbf,$(addprefix world/,$(WANTED_COUNTRIES)))

# Download the raw source file of a country
world/%.osm.pbf:
	wget -N -nv -P world/ https://download.geofabrik.de/$*.osm.pbf

# Filter a raw country (in world/*) to rail-only data (in filtered/*)
filtered/%.osm.pbf: world/%.osm.pbf filter.params
	mkdir -p $(dir $@)
	osmium tags-filter --expressions=filter.params $< -o $@ --overwrite

# Combine all rail-only data (in filtered/*) into one file
output/filtered.osm.pbf: $(subst world,filtered,$(COUNTRIES_PBF))
	mkdir -p $(dir $@)
	osmium merge $^ -o $@ --overwrite

output/freight/filtered.osrm: output/filtered.osm.pbf freight.lua
	mkdir -p output/freight
	cp output/filtered.osm.pbf output/freight/filtered.osm.pbf
	docker run --rm --platform linux/amd64 -m 12g -v $(shell pwd):/opt/host osrm/osrm-backend:v5.22.0 osrm-extract -p /opt/host/freight.lua /opt/host/output/freight/filtered.osm.pbf

	docker run --rm --platform linux/amd64 -v $(shell pwd):/opt/host osrm/osrm-backend:v5.22.0 osrm-partition /opt/host/output/freight/filtered.osrm
	docker run --rm --platform linux/amd64 -v $(shell pwd):/opt/host osrm/osrm-backend:v5.22.0 osrm-customize /opt/host/output/freight/filtered.osrm

output/basic/filtered.osrm: output/filtered.osm.pbf basic.lua
	mkdir -p output/basic
	cp output/filtered.osm.pbf output/basic/filtered.osm.pbf
	docker run --rm --platform linux/amd64 -m 12g -v $(shell pwd):/opt/host osrm/osrm-backend:v5.22.0 osrm-extract -p /opt/host/basic.lua /opt/host/output/basic/filtered.osm.pbf

	docker run --rm --platform linux/amd64 -v $(shell pwd):/opt/host osrm/osrm-backend:v5.22.0 osrm-partition /opt/host/output/basic/filtered.osrm
	docker run --rm --platform linux/amd64 -v $(shell pwd):/opt/host osrm/osrm-backend:v5.22.0 osrm-customize /opt/host/output/basic/filtered.osrm

output/trainguessr/filtered.osrm: output/filtered.osm.pbf trainguessr.lua
	mkdir -p output/trainguessr
	cp output/filtered.osm.pbf output/trainguessr/filtered.osm.pbf
	docker run --rm --platform linux/amd64 -m 12g -v $(shell pwd):/opt/host osrm/osrm-backend:v5.22.0 osrm-extract -p /opt/host/trainguessr.lua /opt/host/output/trainguessr/filtered.osm.pbf

	docker run --rm --platform linux/amd64 -v $(shell pwd):/opt/host osrm/osrm-backend:v5.22.0 osrm-partition /opt/host/output/trainguessr/filtered.osrm
	docker run --rm --platform linux/amd64 -v $(shell pwd):/opt/host osrm/osrm-backend:v5.22.0 osrm-customize /opt/host/output/trainguessr/filtered.osrm

all: output/freight/filtered.osrm output/basic/filtered.osrm output/trainguessr/filtered.osrm

serve-freight: output/freight/filtered.osrm freight.lua
	docker run -t -i --platform linux/amd64 -p 5000:5000 -v $(shell pwd):/opt/host osrm/osrm-backend:v5.22.0 osrm-routed --algorithm mld /opt/host/$<

serve-basic: output/basic/filtered.osrm basic.lua
	docker run -t -i --platform linux/amd64 -p 5000:5000 -v $(shell pwd):/opt/host osrm/osrm-backend:v5.22.0 osrm-routed --algorithm mld /opt/host/$<

serve-trainguessr: output/trainguessr/filtered.osrm trainguessr.lua
	docker run -t -i --platform linux/amd64 -p 5000:5000 -v $(shell pwd):/opt/host osrm/osrm-backend:v5.22.0 osrm-routed --algorithm mld /opt/host/$<

serve: serve-basic
