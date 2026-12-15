#!/usr/bin/env bash
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export GITHUB_OUTPUT="$tmp/out" GITHUB_STEP_SUMMARY="$tmp/summary"
export ACTIVE=sprint/3 SOURCE=sprint/3 COMPONENT=frontend
export HEAD_SHA IMAGE COMMIT_SHA IMAGE_DIGEST
HEAD_SHA=$(printf 'a%.0s' {1..40})
IMAGE=sha256:$(printf 'b%.0s' {1..64})
COMMIT_SHA=$HEAD_SHA
IMAGE_DIGEST=$IMAGE
git() { echo "$HEAD_SHA"; }
docker() {
  local prefix=sprint-3
  if [[ "$SOURCE" == main ]]; then prefix=main; fi
  [[ "$*" == "buildx imagetools inspect ghcr.io/vk-ab-schedule/slotwise-"*":$prefix-aaaaaaaaaaaa" ]] || return 1
  echo "Digest: $IMAGE"
}
gh() {
  [[ "$*" == "attestation verify oci://ghcr.io/vk-ab-schedule/slotwise-"* &&
     "$*" == *"--source-ref refs/heads/$SOURCE --source-digest $HEAD_SHA --deny-self-hosted-runners" &&
     -z "${INVALID_SIGNATURE:-}" ]]
}
export -f git docker gh
verify() { bash scripts/verify-release.sh; }
reject() { if verify >/dev/null; then echo 'Accepted invalid release'; exit 1; fi; }
verify
grep -Fx "front_image=ghcr.io/vk-ab-schedule/slotwise-front@$IMAGE" "$GITHUB_OUTPUT"
SOURCE=sprint/2 reject
ACTIVE=paused reject
COMPONENT=foreign reject
COMMIT_SHA=${HEAD_SHA//a/b} reject
IMAGE_DIGEST=${IMAGE//b/c} reject
IMAGE_DIGEST='' reject
INVALID_SIGNATURE=1 reject
: > "$GITHUB_OUTPUT"
COMPONENT=all COMMIT_SHA='' IMAGE_DIGEST='' SOURCE=main verify
[[ $(wc -l < "$GITHUB_OUTPUT") == 2 ]]
