#!/bin/bash
# Đóng gói app + tweak thành .deb rootless (Dopamine).
# Dùng: build-deb.sh <đường dẫn .app> <file .deb đầu ra>
set -euo pipefail

APP_SOURCE=$1
OUTPUT=$2
HERE=$(cd "$(dirname "$0")" && pwd)
ID=com.binhgold.deviceprofile
WORK=$(mktemp -d)
ROOT=$WORK/root
APP=$ROOT/var/jb/Applications/DeviceProfileSimulator.app
TWEAKS=$ROOT/var/jb/Library/MobileSubstrate/DynamicLibraries
VERSION=$(plutil -extract CFBundleShortVersionString raw "$APP_SOURCE/Info.plist")

mkdir -p "$ROOT/DEBIAN" "$ROOT/var/jb/Applications" "$TWEAKS"
cp -R "$APP_SOURCE" "$APP"
rm -rf "$APP/_CodeSignature"
# ID riêng để không đụng bản IPA đã cài.
plutil -replace CFBundleIdentifier -string "$ID" "$APP/Info.plist"

cat > "$WORK/entitlements.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>application-identifier</key>
	<string>com.binhgold.deviceprofile</string>
	<key>platform-application</key>
	<true/>
	<key>com.apple.private.security.no-container</key>
	<true/>
	<key>com.apple.private.security.no-sandbox</key>
	<true/>
</dict>
</plist>
EOF
codesign --force --sign - --entitlements "$WORK/entitlements.plist" "$APP"

xcrun --sdk iphoneos clang -arch arm64 -arch arm64e -miphoneos-version-min=16.0 \
  -fobjc-arc -fmodules -O2 -Wall -Werror -dynamiclib \
  -install_name /var/jb/Library/MobileSubstrate/DynamicLibraries/SettingsDisplay.dylib \
  -framework Foundation -framework UIKit \
  "$HERE/SettingsDisplay.m" -o "$TWEAKS/SettingsDisplay.dylib"
codesign --force --sign - "$TWEAKS/SettingsDisplay.dylib"

cat > "$TWEAKS/SettingsDisplay.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Filter</key>
	<dict>
		<key>Bundles</key>
		<array>
			<string>com.apple.Preferences</string>
			<string>com.binhgold.deviceprofile</string>
		</array>
	</dict>
</dict>
</plist>
EOF
plutil -lint "$TWEAKS/SettingsDisplay.plist"

cat > "$ROOT/DEBIAN/control" <<EOF
Package: $ID
Name: Device Profile
Version: $VERSION
Architecture: iphoneos-arm64
Section: Tweaks
Maintainer: BINHGOLD
Author: BINHGOLD
Depends: firmware (>= 16.0), mobilesubstrate, uikittools
Description: Xem thông tin máy và đổi chữ hiển thị trong Cài đặt.
EOF

cat > "$ROOT/DEBIAN/postinst" <<'EOF'
#!/var/jb/bin/sh
/var/jb/usr/bin/uicache -p /var/jb/Applications/DeviceProfileSimulator.app || true
/var/jb/usr/bin/killall Preferences 2>/dev/null || true
exit 0
EOF

cat > "$ROOT/DEBIAN/prerm" <<'EOF'
#!/var/jb/bin/sh
if [ "$1" = "remove" ]; then
  /var/jb/usr/bin/uicache -u /var/jb/Applications/DeviceProfileSimulator.app || true
  for dir in /var/jb/var/mobile/Library/Preferences /var/mobile/Library/Preferences; do
    rm -f "$dir/com.binhgold.deviceprofile.display.plist" "$dir/com.binhgold.deviceprofile.status.plist"
  done
  /var/jb/usr/bin/killall Preferences 2>/dev/null || true
fi
exit 0
EOF

find "$ROOT" -type d -exec chmod 755 {} +
chmod 755 "$ROOT/DEBIAN/postinst" "$ROOT/DEBIAN/prerm" "$APP/DeviceProfileSimulator" "$TWEAKS/SettingsDisplay.dylib"

lipo "$TWEAKS/SettingsDisplay.dylib" -verify_arch arm64 arm64e
codesign --verify --strict "$APP"
codesign -d --entitlements - "$APP"
dpkg-deb --root-owner-group -Zgzip -b "$ROOT" "$OUTPUT"
dpkg-deb -I "$OUTPUT"
dpkg-deb -c "$OUTPUT"
