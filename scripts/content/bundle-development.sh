#!/bin/sh
set -eu
# Only this build product is replaceable; source assets and user stores are never touched.
: "${TARGET_BUILD_DIR:?}" "${UNLOCALIZED_RESOURCES_FOLDER_PATH:?}" "${SRCROOT:?}" "${CONFIGURATION:?}"
case "$UNLOCALIZED_RESOURCES_FOLDER_PATH" in /*|*..*) exit 1;; esac
target="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/DevelopmentContent"
if [ -d "$target" ]; then /bin/rm -rf "$target"; fi
if [ "$CONFIGURATION" = Debug ]; then
    source="$SRCROOT/../content/candidates/app-development"
    test -f "$source/manifest.json"
    /usr/bin/ditto "$source" "$target"
fi
