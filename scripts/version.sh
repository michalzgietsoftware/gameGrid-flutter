#!/usr/bin/env bash
# Prints the app version for the commit in the current directory: `git describe --tags --always --dirty`
# (exact tag, `vX.Y.Z-N-g<sha>` ahead of a tag, `-dirty` with local changes, bare sha without a tag).
# Prints `unknown` when git is missing or the directory is not a repository with commits. Never fails.
# Passed to the app as --dart-define=APP_VERSION=... (see agent_docs/environment-setup.md).
git describe --tags --always --dirty 2>/dev/null || echo unknown
