FROM osrm/osrm-backend:v5.22.0

# Railnova uses the freight profile; callers can select basic or trainguessr.
ARG OSRM_PROFILE=freight
COPY output/${OSRM_PROFILE}/ /opt/graph/
CMD ["osrm-routed", "--algorithm", "mld", "/opt/graph/filtered.osrm"]
