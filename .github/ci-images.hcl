# The three images the browser suite runs against (infra/docker-compose.ci.yml),
# for `docker buildx bake`: the contexts and Dockerfiles docker-compose.yml
# builds them from, the planner and the weather service FROM the base built
# in the same bake. CI's images job (.github/workflows/e2e.yml) bakes this
# with docker/bake-action and PUSH=true: GitHub's cache (type=gha) and the
# deploy images' (main's :buildcache, images.hcl) read, GitHub's written,
# and each image pushed to GHCR as <name>:e2e-<sha>, zstd, which unpacks
# faster in each shard. The Mac (`mise run e2e:build`) loads them as
# wingtip/<name>:ci, its own build cache its only one.
variable "REGISTRY" {
  default = "wingtip"
}
variable "TAG" {
  default = "ci"
}
variable "PUSH" {
  default = "false"
}

function "cache_from" {
  params = [name]
  result = PUSH == "true" ? ["type=gha,scope=e2e-${name}", "type=registry,ref=${REGISTRY}/${name}:buildcache"] : []
}
function "cache_to" {
  params = [name]
  result = PUSH == "true" ? ["type=gha,scope=e2e-${name},mode=max"] : []
}
function "output" {
  params = []
  result = PUSH == "true" ? ["type=registry,compression=zstd,force-compression=true,oci-mediatypes=true"] : []
}

group "default" {
  targets = ["gateway", "planner", "weather"]
}

target "gateway" {
  context    = "."
  dockerfile = "services/gateway/Dockerfile"
  tags       = ["${REGISTRY}/gateway:${TAG}"]
  cache-from = cache_from("gateway")
  cache-to   = cache_to("gateway")
  output     = output()
}

target "base" {
  context    = "."
  dockerfile = "services/Dockerfile.base"
  target     = "base"
  cache-from = cache_from("base")
  cache-to   = cache_to("base")
}

target "planner" {
  context    = "."
  dockerfile = "services/planner/Dockerfile"
  contexts   = { wingtip-base = "target:base" }
  tags       = ["${REGISTRY}/planner:${TAG}"]
  cache-from = cache_from("planner")
  cache-to   = cache_to("planner")
  output     = output()
}

target "weather" {
  context    = "."
  dockerfile = "services/weather/Dockerfile"
  contexts   = { wingtip-base = "target:base" }
  tags       = ["${REGISTRY}/weather:${TAG}"]
  cache-from = cache_from("weather")
  cache-to   = cache_to("weather")
  output     = output()
}
