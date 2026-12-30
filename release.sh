#!/usr/bin/env bash
# Builds the app and puts the APK where the admin panel looks for it (branch "apk").
# usage: ./release.sh "What is new"      needs the signing key and google-services.json
set -euo pipefail
cd "$(dirname "$0")"
version=$(sed -n 's/^version: //p' app/pubspec.yaml); name=${version%+*}; code=${version#*+}
# The owner never wants a 10 in a version: 1.1.9 is followed by 1.2.0, and 1.9.9 by version 2.
[[ ! $name =~ ^1\..*[0-9][0-9] ]] || { echo "$name has a two-digit part; after 1.1.9 comes 1.2.0"; exit 1; }
# From version 2 the owner wants 2.01, 2.02, ... pubspec cannot hold that, so 2.0.1 there means 2.01.
if [[ $name =~ ^([2-9]|[1-9][0-9]+)\.0\.([0-9]+)$ ]]; then name=$(printf "%s.%02d" "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"); fi
[ "${1:-}" != --name ] || { echo "$name"; exit 0; }
notes=${1:?say what is new}
signer=b09d27888d7beaf943eac476206aa98cff6795cc754ee6952ebf60a57197855c
tools=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)

(cd app && flutter build apk --release --target-platform android-arm,android-arm64 --build-name "$name")
apk=app/build/app/outputs/flutter-apk/app-release.apk
# A wrong key or number would produce an update that no phone accepts.
[[ $("$tools/apksigner" verify --print-certs "$apk") == *"$signer"* ]] || { echo "wrong signing key"; exit 1; }
[[ $("$tools/aapt2" dump badging "$apk") == *"name='com.theJocker' versionCode='$code' versionName='$name'"* ]] || { echo "stale build"; exit 1; }

out=$(mktemp -d)
git fetch -q origin +refs/heads/apk:refs/remotes/origin/apk 2>/dev/null && git worktree add -q -B apk "$out" origin/apk || git worktree add -q --orphan -b apk "$out"
trap 'git worktree remove --force "$out"' EXIT
file="The-Joker-$name.apk"
[ ! -e "$out/$file" ] || { echo "$name is already released; raise the version"; exit 1; }
cp "$apk" "$out/$file"
cp "$apk" "$out/The-Joker.apk"  # fixed link to share: always the newest build
CODE=$code NAME=$name NOTES=$notes SHA=$(sha256sum "$apk" | cut -d' ' -f1) python3 - > "$out/latest.json" <<'PY'
import json, os
e = os.environ
print(json.dumps({"version_code": int(e["CODE"]), "version_name": e["NAME"], "notes": e["NOTES"], "sha256": e["SHA"],
  "url": f"https://raw.githubusercontent.com/Fares3993/the-joker/apk/The-Joker-{e['NAME']}.apk"}, indent=1))
PY
git -C "$out" add -A
git -C "$out" commit -qm "The Joker $name"
git -C "$out" push -q origin apk
echo "released $name ($code)"
echo "share: https://raw.githubusercontent.com/Fares3993/the-joker/apk/The-Joker.apk"
