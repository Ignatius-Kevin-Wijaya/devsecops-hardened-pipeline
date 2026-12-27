#!/usr/bin/env bash
# Shared helpers for the admission test scripts. Source it, do not run it.
#
# Each case takes the real Deployment manifest, changes one thing, and sends it
# to the API server as a server-side dry run, so the admission webhooks decide
# and nothing is created or pulled.

MANIFEST="${MANIFEST:-k8s/deployment.yml}"
CONTAINER="${CONTAINER:-app}"
failures=0

# kubectl set image prints nothing when the container already has the requested
# image (as in a manifest rendered with that image), so set a sentinel first;
# the second call then always changes the image and prints the manifest.
with_image() {
  kubectl set image --local -f "$MANIFEST" "${CONTAINER}=admission-test.invalid/sentinel:0" -o yaml |
    kubectl set image --local -f - "${CONTAINER}=$1" -o yaml
}

# dry_run <namespace> (manifest on stdin)
dry_run() {
  kubectl apply --dry-run=server -n "$1" -f - 2>&1
}

report() {
  printf '%-5s %s\n' "$1" "$2"
  local line
  while IFS= read -r line; do printf '        %s\n' "$line"; done <<<"$3"
}

# expect_admitted <case> <namespace> <manifest>
expect_admitted() {
  local out
  if out=$(dry_run "$2" <<<"$3"); then
    report PASS "$1: admitted" "$out"
  else
    report FAIL "$1: expected admission" "$out"
    failures=$((failures + 1))
  fi
}

# expect_denied <case> <expected message fragment> <namespace> <manifest>
expect_denied() {
  local out
  if out=$(dry_run "$3" <<<"$4"); then
    report FAIL "$1: admitted, expected denial" "$out"
    failures=$((failures + 1))
  elif grep -qF -- "$2" <<<"$out"; then
    report PASS "$1: denied" "$out"
  else
    report FAIL "$1: denied, but not with \"$2\"" "$out"
    failures=$((failures + 1))
  fi
}

finish() {
  echo
  if ((failures > 0)); then
    echo "${failures} $1 test(s) failed"
    exit 1
  fi
  echo "All $1 tests passed"
}
