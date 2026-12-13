#!/usr/bin/env bats
# tests/theme_gen.bats — contract for zdots-theme-gen.
#
# WHAT: every surface theme artifact under assets/<scheme>/ is generated from a
# single palette source (etc/themes/<scheme>.yaml). WHY: theming used to be a
# ~15-file hand sweep with silent drift; the generator + this --check gate make
# the source authoritative. If a committed asset diverges from its source, this
# fails — catching hand-edits and stale palettes before they ship.

setup() {
  load "setup.bash"
  setup_environment
}

@test "theme-gen: kanagawa-wave surfaces are in sync with their source" {
  run ruby "$REPO_ROOT/libexec/zdots-theme-gen" kanagawa-wave --check
  [ "$status" -eq 0 ]
}

@test "theme-gen: --list includes kanagawa-wave" {
  run ruby "$REPO_ROOT/libexec/zdots-theme-gen" --list
  [ "$status" -eq 0 ]
  [[ "$output" == *"kanagawa-wave"* ]]
}

@test "theme-gen: kanagawa-lotus surfaces are in sync with their source" {
  run ruby "$REPO_ROOT/libexec/zdots-theme-gen" kanagawa-lotus --check
  [ "$status" -eq 0 ]
}

@test "theme-gen: lotus and wave name the same colours, so one template set serves both" {
  run ruby -ryaml -e 'w, l = %w[kanagawa-wave kanagawa-lotus].map { YAML.safe_load_file("#{ARGV[0]}/etc/themes/#{it}.yaml")["palette"].keys }; missing = w - l; abort(missing.join(" ")) unless missing.empty?' "$REPO_ROOT"
  [ "$status" -eq 0 ]
}

@test "theme-gen: --sync installs Alfred themes and repairs drifted iTerm2 Dynamic Profile" {
  local tmp alfred_dir dp_dir dp_file
  tmp="$(mktemp -d)"
  alfred_dir="$tmp/Alfred.alfredpreferences"
  dp_dir="$tmp/DynamicProfiles"
  dp_file="$dp_dir/zdots-kanagawa.json"
  mkdir -p "$alfred_dir/preferences/local/testhash" "$dp_dir"
  printf '{"Profiles":[{"Name":"zdots (Kanagawa)","Guid":"8303DA53-8C0D-446A-B08C-79C326B7FAAB","Use Separate Colors for Light and Dark Mode":false}]}\n' > "$dp_file"
  printf '{"Profiles":[]}\n' > "$dp_dir/kanagawa-wave.json"

  ZDOTS_ALFRED_PREFS_DIR="$alfred_dir" ZDOTS_ITERM_DP_PATH="$dp_file" ZDOTS_GHOSTTY_THEMES_DIR="$tmp/ghostty" ZDOTS_CHROME_EXT_DIRS="$tmp/chrome" ZDOTS_SKIP_WALLPAPER_SYNC=1 \
    run ruby "$REPO_ROOT/libexec/zdots-theme-gen" --sync
  [ "$status" -eq 0 ]
  [ -f "$alfred_dir/themes/theme.fileimport.2D075001-4B61-4E61-8001-000000000001/theme.json" ]
  [ -f "$alfred_dir/themes/theme.fileimport.2D075001-4B61-4E61-8001-000000000002/theme.json" ]
  [ -f "$alfred_dir/preferences/local/testhash/appearance/prefs.plist" ]
  [ ! -e "$dp_dir/kanagawa-wave.json" ]
  run ruby -rjson -e 'p = JSON.parse(File.read(ARGV[0]))["Profiles"][0]; abort unless p["Use Separate Colors for Light and Dark Mode"] == true && p["Background Color (Dark)"] && p["Background Color (Light)"]' "$dp_file"
  [ "$status" -eq 0 ]

  rm -rf "$tmp"
}
