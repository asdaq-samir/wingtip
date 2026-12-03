# What CI adds to the images docker-compose.yml builds, for `docker buildx
# bake -f docker-compose.yml [-f infra/docker-compose.ci.yml] -f
# .github/images.hcl` (docs/CI.md, "images"). Bake reads each service's
# build from the compose file itself: its context, Dockerfile and the
# `wingtip-base` context (`service:base` becomes `target:base`, so one bake
# builds the base once for every image on it); the browser suite's tags
# come from infra/docker-compose.ci.yml's `image:` (E2E_REGISTRY, E2E_TAG).
# This file adds only each image's cache and, on main's push, its tags.
#
# REGISTRY is ghcr.io/<owner>/<repo>. SHA is set on main's push alone
# (ci.yml's images job): each image is then tagged sha-<SHA> and latest
# and writes its layer cache to <image>:buildcache in GHCR, which every
# build reads; anywhere else the cache goes to GitHub's (type=gha), one
# scope an image, as the repository's cache budget holds it.
variable "REGISTRY" {
  default = ""
}
variable "SHA" {
  default = ""
}

# The images main ships, and the browser suite's three.
group "ship" {
  targets = ["base", "ml", "retrain", "charts", "planner", "ingest", "weather", "gateway"]
}
group "e2e" {
  targets = ["gateway", "planner", "weather"]
}

target "ci" {
  name       = image
  matrix     = { image = ["base", "ml", "retrain", "charts", "planner", "ingest", "weather", "gateway"] }
  tags       = SHA == "" ? null : ["${REGISTRY}/${image}:sha-${SHA}", "${REGISTRY}/${image}:latest"]
  cache-from = ["type=gha,scope=e2e-${image}", "type=registry,ref=${REGISTRY}/${image}:buildcache"]
  cache-to   = [SHA == "" ? "type=gha,scope=e2e-${image},mode=max" : "type=registry,ref=${REGISTRY}/${image}:buildcache,mode=max,image-manifest=true,oci-mediatypes=true"]
}
