#!/bin/bash
# Puts the APK of one app on the public release "test-builds", and leaves the other app's file alone.
# Both apps can do this at the same time: each changes only its own file, whose label says the build and commit.
# The text is made from both labels, and made again if they changed meanwhile.
# Usage: GH_TOKEN=... publish-test-build.sh kelowna-prayer-times-with-flipclock.apk
set -euo pipefail

TAG=test-builds
MOBILE=kelowna-prayer-times-with-flipclock.apk
WATCH=kelowna-prayer-times-watch.apk
RELEASES="repos/$GITHUB_REPOSITORY/releases"
REPO_URL="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY"

apk="$1"
name="$(basename "$apk")"
build=$((1000 + GITHUB_RUN_NUMBER))
case "$name" in
  "$MOBILE") app="Mobile app" ;;
  "$WATCH") app="Watch app" ;;
  *) echo "Unknown file $name"; exit 1 ;;
esac

release() { gh api "$RELEASES/tags/$TAG"; }
# "id label" of a file, or nothing
asset() { release | jq -r --arg name "$1" '.assets[] | select(.name == $name) | "\(.id) \(.label)"'; }

row() {
  local label
  label="$(asset "$1")"
  if [[ "$label" =~ build\ ([0-9]+),\ commit\ ([0-9a-f]{40}) ]]; then
    echo "| $2 | [$1]($REPO_URL/releases/download/$TAG/$1) | ${BASH_REMATCH[1]} | [${BASH_REMATCH[2]:0:7}]($REPO_URL/tree/${BASH_REMATCH[2]}) |"
  else
    echo "| $2 | Not there yet | | |"
  fi
}

text() {
  local mobile watch
  mobile="$(row "$MOBILE" "**Mobile app**, for phones and tablets with Android 8 or newer")"
  watch="$(row "$WATCH" "**Watch app**, for watches with Wear OS 3 or newer, such as the Galaxy Watch 5")"
  cat << END
Unofficial test builds from a personal fork. They are **not from the Kelowna Islamic Center**, and not checked by it.

| App | Download | Build | From commit |
| --- | --- | --- | --- |
$mobile
$watch

- Each file is replaced by the next build. The addresses stay the same.
- The mobile app has prayer times and alerts, but no announcements. It can't be installed over the app from the Play Store: uninstall that one first.
- How to install the watch app: [instructions]($REPO_URL/blob/add-flipclock-reminders-galaxyWear/wear/README.md#install-on-a-watch-over-wi-fi)
- For the source code, open the commit in the table. The "Source code" files below are not from these builds.
END
}

if ! release > /dev/null 2>&1; then
  # If the other app makes it at the same moment, one of the two fails and uses the release of the other
  gh release create "$TAG" -R "$GITHUB_REPOSITORY" --prerelease --title "Test builds" --notes "Unofficial test builds" ||
    { sleep 5; release > /dev/null; }
fi

old="$(asset "$name")"
if [[ "$old" =~ build\ ([0-9]+), ]] && [ "${BASH_REMATCH[1]}" -gt "$build" ]; then
  echo "::notice::Build ${BASH_REMATCH[1]} is already published, so the older build $build is left out."
  exit 0
fi

# Uploads under another name first, so a failed upload leaves the old file in place
folder="$(mktemp -d)"
cp "$apk" "$folder/new-$name"
gh release upload "$TAG" "$folder/new-$name" -R "$GITHUB_REPOSITORY" --clobber
new="$(asset "new-$name")"
[ -n "$new" ] || { echo "::error::The uploaded file isn't on the release."; exit 1; }
[ -z "$old" ] || gh api --silent -X DELETE "$RELEASES/assets/${old%% *}"
gh api --silent -X PATCH "$RELEASES/assets/${new%% *}" -f "name=$name" -f "label=$app, build $build, commit $GITHUB_SHA"

id="$(release | jq -r .id)"
latest="$(text)"
for _ in 1 2 3 4 5; do
  written="$latest"
  gh api --silent -X PATCH "$RELEASES/$id" -f "body=$written"
  sleep 3
  latest="$(text)"
  [ "$latest" != "$written" ] || break
done
[ "$latest" = "$written" ] || { echo "::error::The text of the release may be out of date. Run this job again."; exit 1; }
echo "Published: $REPO_URL/releases/tag/$TAG"
