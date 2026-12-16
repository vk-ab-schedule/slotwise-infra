#!/usr/bin/env bash
# Resolve both trusted repository names locally. Never accept an image URL as input.
set -euo pipefail

case "$COMPONENT" in
  backend|frontend) parts=("${COMPONENT%end}") ;;
  all) parts=(back front); [[ -z "$COMMIT_SHA$IMAGE_DIGEST" ]] ;;
  *) exit 1 ;;
esac
if [[ "$SOURCE" != main ]]; then
  [[ "$SOURCE" =~ ^sprint/[0-9]+$ && "$SOURCE" == "$ACTIVE" ]]
fi
if [[ -n "$COMMIT_SHA$IMAGE_DIGEST" ]]; then
  [[ "$COMMIT_SHA" =~ ^[0-9a-f]{40}$ && "$IMAGE_DIGEST" =~ ^sha256:[0-9a-f]{64}$ ]]
fi

for part in "${parts[@]}"; do
  repo="vk-ab-schedule/slotwise-$part"
  image="ghcr.io/$repo"
  sha=$(git ls-remote --exit-code "https://github.com/$repo.git" "refs/heads/$SOURCE" | cut -f1)
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]]
  if [[ -n "$COMMIT_SHA" && "$COMMIT_SHA" != "$sha" ]]; then
    echo "::error::Stale commit for $repo on $SOURCE"
    exit 1
  fi
  tag="${SOURCE//\//-}-${sha:0:12}"
  manifest=$(docker buildx imagetools inspect "$image:$tag")
  digest=$(awk '$1 == "Digest:" {print $2; exit}' <<< "$manifest")
  [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
  [[ -z "$IMAGE_DIGEST" || "$IMAGE_DIGEST" == "$digest" ]]
  gh attestation verify "oci://$image@$digest" --repo "$repo" \
    --signer-workflow "$repo/.github/workflows/release.yml" \
    --source-ref "refs/heads/$SOURCE" --source-digest "$sha" --deny-self-hosted-runners
  echo "${part}_image=$image@$digest" >> "$GITHUB_OUTPUT"
  echo "$repo $sha → $digest" >> "$GITHUB_STEP_SUMMARY"
done
