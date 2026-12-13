#!/usr/bin/env bash
# Cut and publish releases. clashogram/__init__.py holds the one version.
#
#   release.sh patch|minor|major  bump the version, verify, commit, tag
#   release.sh publish            push the current branch and its version tag
set -euo pipefail

INIT="clashogram/__init__.py"

current_version() {
    sed -n "s/^__version__ = '\([^']*\)'/\1/p" "$INIT"
}

bump() {
    local part=${1:-}
    case $part in
        patch|minor|major) ;;
        *) echo "usage: release.sh patch|minor|major" >&2; exit 1 ;;
    esac

    [[ -z "$(git status --porcelain)" ]] || {
        echo "release: working tree not clean, commit or stash first" >&2
        exit 1
    }

    local old new
    old=$(current_version)
    [[ $old =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]] || {
        echo "release: unexpected version in $INIT: $old" >&2
        exit 1
    }
    case $part in
        major) new="$((BASH_REMATCH[1] + 1)).0.0" ;;
        minor) new="${BASH_REMATCH[1]}.$((BASH_REMATCH[2] + 1)).0" ;;
        patch) new="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.$((BASH_REMATCH[3] + 1))" ;;
    esac

    make verify

    sed -i "s/^__version__ = '[^']*'/__version__ = '$new'/" "$INIT"
    git add "$INIT"
    git commit -m "Release v$new"
    git tag -a "v$new" -m "Release v$new"

    echo "release: tagged v$new on $(git branch --show-current)"
    echo "release: run 'make release-publish' to push the branch and the tag"
}

publish() {
    local branch version tag
    branch=$(git branch --show-current)
    version=$(current_version)
    tag="v$version"

    git rev-parse -q --verify "refs/tags/$tag" >/dev/null || {
        echo "publish: no local tag $tag; run make release-patch/minor/major first" >&2
        exit 1
    }

    git push origin "$branch"
    git push origin "$tag"
    echo "publish: pushed $branch and $tag"
}

case ${1:-} in
    patch|minor|major) bump "$1" ;;
    publish) publish ;;
    *) echo "usage: release.sh patch|minor|major|publish" >&2; exit 1 ;;
esac
