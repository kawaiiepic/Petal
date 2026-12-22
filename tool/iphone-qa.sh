set -euo pipefail
mkdir -p captures
device=$(xcrun simctl list devices available -j | python3 -c '
import sys,json
devices=json.load(sys.stdin)["devices"]
phones=[d for os in sorted(devices,reverse=True) if ".iOS-" in os for d in devices[os] if d["name"].startswith("iPhone")]
print(next((d for d in phones if d["name"] in ["iPhone 17","iPhone 16"]),phones[0])["udid"])')
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" build/ios/iphonesimulator/Runner.app
app=dev.blossomvale.petal
dir=$(xcrun simctl get_app_container "$device" "$app" data)/Documents
xcrun simctl launch --stdout="$PWD/captures/app.log" --stderr="$PWD/captures/error.log" "$device" "$app"
for mode in dark light; do
  if [[ "$mode" = dark ]]; then ui=light; else ui=dark; fi
  xcrun simctl ui "$device" appearance "$ui"
  for path in downloads settings settings/library settings/appearance settings/storage settings/playback settings/network collection history friends notifications profile/p2 stats home-layout addons licenses search movie series login; do
    name="$mode-${path//\//-}"
    echo "$name"
    path="$path?appearance=$mode"
    if [[ "$path" == movie* || "$path" == series* ]]; then path="$path&tmdb=41"; fi
    echo "/$path" > "$dir/next"
    for n in {1..45}; do
      if [[ "$(cat "$dir/ready" 2>/dev/null || true)" = "/$path" ]]; then break; fi
      sleep 1
    done
    xcrun simctl io "$device" screenshot "captures/$name.png"
    test "$(cat "$dir/ready")" = "/$path"
  done
done
