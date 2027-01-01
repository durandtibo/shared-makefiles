ifndef GIT_MK_INCLUDED
GIT_MK_INCLUDED := 1

# Targets for common git housekeeping tasks.
#
# Optional variables (set before including this file, or on the command line):
#   GIT_MAIN_BRANCH ?= main     # branch kept by git-delete-branches
#   GIT_REMOVE_WORKTREES ?= 0   # 1 removes the clean worktrees that hold a deleted branch

GIT_MAIN_BRANCH ?= main
GIT_REMOVE_WORKTREES ?= 0

# Deletes every local branch except GIT_MAIN_BRANCH with `git branch -D` (even if unmerged).
# git cannot delete a checked-out branch. Entries of worktrees whose directory no longer exists are
# pruned first. A branch checked out in another worktree is reported with its path, unless
# GIT_REMOVE_WORKTREES=1: the worktree is then removed (with its ignored files). git refuses to
# remove the main worktree, a locked one, or one with modified or untracked files.
.PHONY: git-delete-branches
git-delete-branches: ## Delete all local branches except GIT_MAIN_BRANCH (default: main)
	@echo "🧹 Deleting all local branches except $(GIT_MAIN_BRANCH)..."
	@git worktree prune
	@current="$$(git rev-parse --show-toplevel 2>/dev/null)"; \
	git for-each-ref --format='%(refname:lstrip=2)%09%(worktreepath)' refs/heads | { \
		failed=0; deleted=0; \
		while IFS="$$(printf '\t')" read -r branch worktree; do \
			[ "$$branch" = '$(GIT_MAIN_BRANCH)' ] && continue; \
			if [ '$(GIT_REMOVE_WORKTREES)' = '1' ] && [ -n "$$worktree" ] && [ "$$worktree" != "$$current" ]; then \
				git worktree remove "$$worktree" && echo "Removed worktree $$worktree" && worktree=''; \
			fi; \
			if [ -n "$$worktree" ] && [ "$$worktree" != "$$current" ]; then \
				echo "⚠️ Warning: could not delete $$branch: checked out in worktree $$worktree"; \
				echo "   Remove it with: git worktree remove '$$worktree' (or set GIT_REMOVE_WORKTREES=1)"; \
				failed=$$((failed + 1)); \
			else \
				if git branch -D "$$branch"; then deleted=$$((deleted + 1)); \
				else echo "⚠️ Warning: could not delete $$branch"; failed=$$((failed + 1)); fi; \
				fi; \
		done; \
		if [ "$$failed" -eq 0 ]; then \
			echo "✅ Local branches cleaned up: $$deleted deleted"; \
		else \
			echo "⚠️ Local branches cleaned up: $$deleted deleted, $$failed could not be deleted"; \
		fi; \
	}

endif
