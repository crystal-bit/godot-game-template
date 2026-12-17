#!/bin/bash
set -eo pipefail
GODOT_BIN="${1:-${GODOT_BIN:-godot}}"

if ! which "$GODOT_BIN" >/dev/null; then
  echo "Error: '$GODOT_BIN' binary executable not found."
  echo "Please ensure '$GODOT_BIN' is in your PATH."
  echo "Your path is:\n$PATH"
  exit 1
fi

# Log godot binary info
GODOT_PATH=$(which $GODOT_BIN)
GODOT_V=$($GODOT_BIN --version)
echo "Building with $GODOT_V (binary path:$GODOT_PATH)"
echo ""

# Warn if the Godot binary's major.minor differs from project.godot's version
GODOT_MAJOR_MINOR=$(echo "$GODOT_V" | sed -nE 's/^([0-9]+\.[0-9]+).*/\1/p')
PROJECT_GODOT_VERSION=$(sed -nE 's/^config\/features=PackedStringArray\("([0-9]+\.[0-9]+)[^"]*".*/\1/p' project.godot)
if [ -n "$GODOT_MAJOR_MINOR" ] && [ -n "$PROJECT_GODOT_VERSION" ] && [ "$GODOT_MAJOR_MINOR" != "$PROJECT_GODOT_VERSION" ]; then
  echo "Warning: Godot binary version ($GODOT_V) does not match project.godot's Godot version ($PROJECT_GODOT_VERSION)."
fi

# Derive export name
PROJECT_NAME=$(grep '^config/name=' project.godot | sed -E 's/config\/name="([^"]+)"/\1/')
GAME_VERSION=$(grep '^config/version=' project.godot | sed -E 's/config\/version="([^"]+)"/\1/')
GODOT_VERSION=$($GODOT_BIN --version)
if [ -z "$PROJECT_NAME" ] || [ -z "$GAME_VERSION" ]; then
  echo "Error: Could not extract config/name or config/version from project.godot"
  exit 1
fi
EXPORT_NAME="${PROJECT_NAME}-${GAME_VERSION}-[godot.$GODOT_VERSION]"

# Check for uncommitted changes or untracked files in the Git workspace
if [ -n "$(git status --porcelain)" ]; then
  echo "Warning: There are uncommitted changes or untracked files in the Git workspace."
  echo "Please commit/stash them before building"
  echo "Do you want to continue? [y/Y to continue]"
  read ans
  if [ $ans != "y" ]; then
    exit 0
  fi
fi

# Export the game and redirect Godot output to a file
export_game() {
  local export_preset="$1"
  local output_dir="$2"
  local build_name="$3"
  local build_type="${4:-release}"

  local godot_flag
  local logfile
  if [ "$build_type" = "debug" ]; then
    godot_flag="--export-debug"
    logfile="$output_dir/build-debug.log"
  else
    godot_flag="--export-release"
    logfile="$output_dir/build-release.log"
  fi

  # Get the current date and time
  current_datetime=$(date "+%Y-%m-%d %H:%M:%S")

  # Get the current Git commit hash (if available)
  git_commit=$(git rev-parse --short HEAD 2>/dev/null || echo "No Git commit available")

  echo "Building $export_preset ($build_type)..."
  mkdir -p "$output_dir"
  {
    echo "$current_datetime - $PROJECT_NAME - $build_type - Git commit: $git_commit"
  } > "$logfile"

  local status=0
  $GODOT_BIN --headless "$godot_flag" "$export_preset" "$output_dir/$build_name" >> "$logfile" 2>&1 || status=$?

  # Godot can fail an export yet still exit with status 0, so never trust the
  # exit code alone: require that the output artifact actually exists.
  # - https://github.com/godotengine/godot/pull/99254  
  # - https://github.com/godotengine/godot/issues/122169
  # - https://github.com/godotengine/godot/issues/94957
  # - https://github.com/godotengine/godot/issues/85062  (closed, still a problem)
  # Command-line docs: https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html
  if [ "$status" -ne 0 ] || [ ! -e "$output_dir/$build_name" ]; then
    echo "Error: failed to export '$export_preset' ($build_type), exit code $status." >&2
    if [ -e "$output_dir/$build_name" ]; then
      : # artifact exists but Godot reported failure; keep it for inspection
    elif [ "$status" -eq 0 ]; then
      echo "Godot reported no error but did not create '$output_dir/$build_name'." >&2
      echo "Do you have the export templates for this preset installed?" >&2
    fi
    if [ -e "$logfile" ]; then
      echo "--- Error output from $logfile ---" >&2
      { grep -aE '^(ERROR|WARNING|SCRIPT ERROR|FATAL)' -A3 "$logfile" || tail -n 20 "$logfile"; } >&2
      echo "----------------------------------" >&2
      echo "Full log: $logfile" >&2
    fi
    exit 1
  fi

  echo "Done."
  echo ""
}

pack_web_build() {
  local output_dir="$1"
  local build_name="$2"

  mv "$output_dir/$build_name" "$output_dir/index.html"
  rm -f "$output_dir/build.log"

  local zip_path="${output_dir}.zip"
  (cd "$output_dir" && zip -r "../$(basename "$zip_path")" .)
  echo "Web build packed: $zip_path\n"
}

export_game "Linux/X11" "builds/$EXPORT_NAME/linux" "$EXPORT_NAME.x86_64" "release"
export_game "Linux/X11" "builds/$EXPORT_NAME/linux" "$EXPORT_NAME.debug.x86_64" "debug"

export_game "Windows Desktop" "builds/$EXPORT_NAME/windows" "$EXPORT_NAME.exe"       "release"
export_game "Windows Desktop" "builds/$EXPORT_NAME/windows" "$EXPORT_NAME.debug.exe" "debug"

export_game "macOS" "builds/$EXPORT_NAME/osx" "$EXPORT_NAME.zip" "release"
export_game "macOS" "builds/$EXPORT_NAME/osx" "$EXPORT_NAME.debug.zip" "debug"

export_game "Web" "builds/$EXPORT_NAME/web" "$EXPORT_NAME.html" 
pack_web_build "builds/$EXPORT_NAME/web" "$EXPORT_NAME.html"
