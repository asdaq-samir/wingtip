#!/usr/bin/env bash
# The App Store build (release.yml, testflight): archived, signed with the
# App Store Connect key and exported as an .ipa, whose push entitlement
# is checked, then handed to fastlane's pilot (preinstalled on GitHub's
# macOS images), which uploads it, waits for Apple's processing, sets its
# What to Test from docs/store/beta/what-to-test.txt, adds it to the beta
# group Pilots and asks for Beta App Review (docs/store/beta.md).
# Env: KEY_ID, KEY_P8, ISSUER, TEAM, WINGTIP_URL, WINGTIP_BUNDLE_ID,
# RUN_NUMBER, RUNNER_TEMP.
set -euo pipefail
key="$RUNNER_TEMP/AuthKey_$KEY_ID.p8"
api_key="$RUNNER_TEMP/asc_api_key.json"
trap 'rm -f "$key" "$api_key"' EXIT
printf '%s' "$KEY_P8" > "$key"
host=$(python3 -c "from urllib.parse import urlparse; print(urlparse('$WINGTIP_URL').hostname)")
auth=(-allowProvisioningUpdates -authenticationKeyPath "$key" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ISSUER")
xcodebuild -project apps/ios/Wingtip.xcodeproj -scheme Wingtip -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$RUNNER_TEMP/Wingtip.xcarchive" "${auth[@]}" \
  DEVELOPMENT_TEAM="$TEAM" WINGTIP_BUNDLE_ID="$WINGTIP_BUNDLE_ID" WINGTIP_HOST="$host" \
  CURRENT_PROJECT_VERSION="$RUN_NUMBER" archive | tail -40
cat > "$RUNNER_TEMP/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>automatic</string>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$RUNNER_TEMP/Wingtip.xcarchive" \
  -exportOptionsPlist "$RUNNER_TEMP/ExportOptions.plist" -exportPath "$RUNNER_TEMP/export" "${auth[@]}"
# Push in the App Store build is production: project.yml keeps
# aps-environment development, which the archive's development signing
# needs, and the export re-signs with the distribution profile, whose
# aps-environment (production) Xcode writes in (docs/NATIVE.md).
ipa=$(ls "$RUNNER_TEMP"/export/*.ipa | sed -n 1p)
rm -rf "$RUNNER_TEMP/ipa" && mkdir -p "$RUNNER_TEMP/ipa" && unzip -q "$ipa" -d "$RUNNER_TEMP/ipa"
codesign -d --entitlements - --xml "$RUNNER_TEMP"/ipa/Payload/*.app 2>/dev/null | plutil -extract aps-environment raw -o - - | grep -x production > /dev/null \
  || { echo "::error::the exported app's aps-environment is not production"; exit 1; }
# fastlane's App Store Connect API key file (docs.fastlane.tools/app-store-connect-api).
jq -n --arg id "$KEY_ID" --arg issuer "$ISSUER" --arg key "$KEY_P8" '{key_id: $id, issuer_id: $issuer, key: $key}' > "$api_key"
# Pilots is an external group: distribute_external adds the build to it
# and asks for Beta App Review where the version needs one. 20 minutes
# for Apple's processing: the job has 45, the archive takes the rest.
fastlane pilot upload --api_key_path "$api_key" --ipa "$ipa" --app_identifier "$WINGTIP_BUNDLE_ID" \
  --changelog "$(cat docs/store/beta/what-to-test.txt)" --groups Pilots --distribute_external true \
  --wait_processing_timeout_duration 1200
