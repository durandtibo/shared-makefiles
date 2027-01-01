#!/usr/bin/env bash
# Test that `git-delete-branches` deletes every local branch except the main one.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

fail() {
	echo "FAIL: $1" >&2
	exit 1
}

cd "$work"
git init -q -b main .
git config user.email test@example.com
git config user.name test
git commit -q --allow-empty -m init
git branch feat/a
git branch bugfix/b
git branch maintenance
cat >Makefile <<MK
include $repo_root/git.mk
MK

# Checked out on main: every other branch is deleted, main (and similar names) is kept only if exact.
out="$(make git-delete-branches 2>&1)" || fail "target should succeed"
grep -q "3 deleted" <<<"$out" || fail "should report 3 deleted branches"
[ "$(git branch --format='%(refname:short)')" = "main" ] || fail "only main should remain"

# Custom main branch; the checked-out branch is skipped with a warning.
git branch feat/c
git checkout -q -b dev
out="$(make git-delete-branches GIT_MAIN_BRANCH=main 2>&1)" || fail "should not fail on the current branch"
grep -q "1 deleted" <<<"$out" || fail "should report 1 deleted branch"
grep -q "could not delete dev" <<<"$out" || fail "current branch should be reported"
[ "$(git branch --format='%(refname:short)' | sort | tr '\n' ' ')" = "dev main " ] || fail "dev and main should remain"

# A branch whose worktree directory is gone is pruned, then deleted.
git checkout -q main
git worktree add -q -b feat/stale "$work/stale"
mv "$work/stale" "$work/moved"
make git-delete-branches >/dev/null 2>&1 || fail "should succeed with a stale worktree"
[ "$(git branch --format='%(refname:short)')" = "main" ] || fail "stale worktree branch should be deleted"

# A branch checked out in a worktree is kept, and the worktree path is reported.
git worktree add -q -b feat/wt "$work/a worktree"
out="$(make git-delete-branches 2>&1)" || fail "should not fail on a worktree branch"
grep -q "could not delete feat/wt: checked out in worktree .*a worktree" <<<"$out" || fail "worktree should be reported"
grep -q "1 could not be deleted" <<<"$out" || fail "failure should be counted"
[ -d "$work/a worktree" ] || fail "worktree should be kept by default"

# GIT_REMOVE_WORKTREES=1 keeps a worktree with untracked files.
touch "$work/a worktree/untracked"
make git-delete-branches GIT_REMOVE_WORKTREES=1 >/dev/null 2>&1 || fail "should not fail on a dirty worktree"
[ -f "$work/a worktree/untracked" ] || fail "dirty worktree should be kept"
git rev-parse -q --verify feat/wt >/dev/null || fail "branch of a dirty worktree should be kept"

# GIT_REMOVE_WORKTREES=1 never removes the worktree that make runs in.
mv "$work/a worktree/untracked" "$work/untracked"
make -C "$work/a worktree" -f "$work/Makefile" git-delete-branches GIT_REMOVE_WORKTREES=1 >/dev/null 2>&1 ||
	fail "should not fail from a linked worktree"
[ -d "$work/a worktree" ] || fail "current worktree should be kept"

# GIT_REMOVE_WORKTREES=1 removes a clean worktree and deletes its branch.
make git-delete-branches GIT_REMOVE_WORKTREES=1 >/dev/null 2>&1 || fail "should remove a clean worktree"
[ ! -e "$work/a worktree" ] || fail "clean worktree should be removed"
[ "$(git branch --format='%(refname:short)')" = "main" ] || fail "only main should remain"
echo "PASS"
