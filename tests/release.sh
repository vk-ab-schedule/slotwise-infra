#!/usr/bin/env bash
# Run real release selection and recording on localhost. No SSH, registry or Docker daemon.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp -R ansible "$tmp/ansible"
cd "$tmp"
export ANSIBLE_CONFIG="$PWD/ansible/ansible.cfg"
export PATH="$PWD:$PATH"
export ANSIBLE_PYTHON_INTERPRETER=auto_silent
mkdir stand
cat >inventory <<'INI'
[stand]
slotwise ansible_connection=local ansible_user=operator
INI
cp -R ansible/inventories/stand/group_vars .
cat >docker <<'MOCK'
#!/bin/sh
echo "$* $BACK_IMAGE $FRONT_IMAGE" >> "$TEST_TRACE"
MOCK
chmod +x docker
export TEST_TRACE="$PWD/trace"
echo '[]' >ansible/roles/docker/tasks/main.yml
echo '[]' >ansible/roles/nginx/tasks/main.yml
echo '- assert: {that: "not fail_smoke | default(false) | bool"}' >ansible/tasks/smoke.yml
export ADMIN_EMAIL=admin@example.org ADMIN_PASSWORD=examplepass123 DB_PASSWORD=exampledatabase123456 POSTGRES_PASSWORD=examplepostgres123456 SWAGGER_PASSWORD=test_123456789012345678901234
export GHCR_TOKEN=''
export BACK_IMAGE=ghcr.io/vk-ab-schedule/slotwise-back@sha256:$(printf 'a%.0s' {1..64})
export FRONT_IMAGE=ghcr.io/vk-ab-schedule/slotwise-front@sha256:$(printf 'b%.0s' {1..64})
run() {
  : >trace
  ansible-playbook -i inventory "ansible/playbooks/$1.yml" \
    -e '{"ansible_become":false,"stand_admins":["operator"]}' -e "release_dir=$PWD/stand" "${@:2}" >log || { cat log; return 1; }
}
run deploy -e component=infrastructure
[[ ! -e stand/.env ]]
run deploy -e component=all
snapshot=$(basename stand/releases/*.env .env)
cp stand/.env baseline
grep -Fx "BACK_IMAGE=$BACK_IMAGE" baseline
grep -Fx "FRONT_IMAGE=$FRONT_IMAGE" baseline
export FRONT_IMAGE=${FRONT_IMAGE//bbbb/cccc}
old_back=$BACK_IMAGE
export BACK_IMAGE=''
run deploy -e component=frontend
grep -F -- "--no-deps --wait --wait-timeout 180 nginx $old_back $FRONT_IMAGE" trace
grep -Fx "BACK_IMAGE=$old_back" stand/.env
grep -Fx "FRONT_IMAGE=$FRONT_IMAGE" stand/.env
old_front=$FRONT_IMAGE
export BACK_IMAGE=${old_back//aaaa/dddd} FRONT_IMAGE=''
run deploy -e component=backend
grep -F -- "--no-deps --wait --wait-timeout 180 backend $BACK_IMAGE $old_front" trace
grep -Fx "FRONT_IMAGE=$old_front" stand/.env
grep -Fx "BACK_IMAGE=$BACK_IMAGE" stand/.env
cp stand/.env successful
if run deploy -e component=backend -e fail_smoke=true >/dev/null; then exit 1; fi
cmp successful stand/.env
[[ -f stand/.pending ]]
if run deploy -e component=backend >/dev/null; then exit 1; fi
[[ ! -s trace ]]
run rollback -e "rollback_id=$snapshot" -e accept_schema=true
cmp baseline stand/.env
[[ ! -f stand/.pending ]]
echo 'Independent releases and recovery passed'
