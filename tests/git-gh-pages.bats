#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

setup() {
  TMP="$(mktemp -d)"
  export HOME="$TMP/home"; mkdir -p "$HOME"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export STUB_LOG="$TMP/git-calls.log"
  mkdir -p "$TMP/stubs" "$TMP/work"
  cat > "$TMP/stubs/git" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "$STUB_LOG"
[ "$1" = "${STUB_FAIL_ON:-}" ] && exit 1
exit 0
STUB
  chmod +x "$TMP/stubs/git"
  SCRIPT="$BATS_TEST_DIRNAME/../bin/git-gh-pages"
  cd "$TMP/work"
}

teardown() {
  rm -rf "$TMP"
}

@test "gh-pages: success runs the git steps in order and creates index.html" {
  run env PATH="$TMP/stubs:$PATH" bash "$SCRIPT" <<< $'alice\nrepo1'
  [ "$status" -eq 0 ]
  [[ "$output" == *"Complete"* ]]
  [ "$(cat index.html)" = "My Page" ]
  expected=$'stash\ncheckout -b gh-pages\nadd .\ncommit -a -m Initial commit\nremote add origin https://github.com/alice/repo1.git\npush -u origin gh-pages'
  [ "$(cat "$STUB_LOG")" = "$expected" ]
}

@test "gh-pages: stops and never pushes when git checkout fails" {
  run env STUB_FAIL_ON=checkout PATH="$TMP/stubs:$PATH" bash "$SCRIPT" <<< $'alice\nrepo1'
  [ "$status" -ne 0 ]
  [ ! -f index.html ]
  [ "$(cat "$STUB_LOG")" = $'stash\ncheckout -b gh-pages' ]
  run grep -q '^push' "$STUB_LOG"
  [ "$status" -ne 0 ]
}

@test "gh-pages: fails with command-not-found when git is missing from PATH" {
  mkdir -p "$TMP/empty"
  run -127 env PATH="$TMP/empty" /bin/bash "$SCRIPT" <<< $'alice\nrepo1'
  [ "$status" -eq 127 ]
  [[ "$output" == *"git"* ]]
  [ ! -f index.html ]
}

@test "gh-pages: positional arguments are ignored, names come from the prompts" {
  run env PATH="$TMP/stubs:$PATH" bash "$SCRIPT" ignored-user ignored-repo <<< $'alice\nrepo1'
  [ "$status" -eq 0 ]
  grep -q 'github.com/alice/repo1.git' "$STUB_LOG"
  run grep -q 'ignored' "$STUB_LOG"
  [ "$status" -ne 0 ]
}
