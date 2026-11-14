Railnova uses these files to build a Docker image with the OSRM graph and push
it to its private AWS registry. You may use them under the same 2-Clause BSD
licence, but they may not be very useful to you as they are.

The image serves only one profile. It uses `freight` by default. To pack the
TrainGuessr graph instead (build it first):

```sh
docker build --build-arg OSRM_PROFILE=trainguessr -f railnova/Dockerfile .
```

