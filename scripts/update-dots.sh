#!/usr/bin/env bash
# Update this checkout without losing its own commits: merge the fork (origin)
# and the original end4-pC (upstream), push the result to the fork, then
# restart the shell. Stops without changing anything if something is in the way.
#
#   update-dots.sh [--no-restart]

UPSTREAM_URL="https://github.com/pctrade/end4-pC.git"

stop() {
    printf '\nNot updated: %s\n' "$1" >&2
    exit 1
}

main() {
    cd "$(dirname "$(readlink -f "$0")")" && cd "$(git rev-parse --show-toplevel)" \
        || stop "this folder is not a git checkout."
    [ "$(git branch --show-current)" = main ] || stop "the checkout is not on the main branch."
    [ -z "$(git status --porcelain --untracked-files=no)" ] \
        || stop "there are uncommitted changes in $PWD. Commit them first."

    git remote get-url upstream >/dev/null 2>&1 || git remote add upstream "$UPSTREAM_URL"
    git fetch origin main || stop "could not reach your fork."
    git fetch upstream main || stop "could not reach the original repo."

    local before remote
    before=$(git rev-parse HEAD)
    for remote in origin upstream; do
        if ! git merge --no-edit "$remote/main"; then
            git merge --abort 2>/dev/null
            git reset -q --keep "$before"
            stop "changes in $remote conflict with yours. Your version was kept."
        fi
    done

    if [ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]; then
        git push origin main || echo "Updated here, but could not push to your fork." >&2
    fi

    if [ "$(git rev-parse HEAD)" = "$before" ]; then
        echo "Already up to date."
        exit 0
    fi
    git --no-pager log --oneline --no-merges "$before..HEAD"
    echo "Updated."

    if [ "$1" != --no-restart ]; then
        killall qs 2>/dev/null
        sleep 0.5
        setsid qs -c end4-pC >/tmp/qs.log 2>&1 </dev/null &
    fi
    exit 0
}

# Everything is in a function so bash has read it all before git replaces this file
main "$@"
