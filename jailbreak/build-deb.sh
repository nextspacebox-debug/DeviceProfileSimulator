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

# Đóng gói bằng Python có sẵn, không cần cài dpkg.
python3 - "$ROOT" "$OUTPUT" <<'EOF'
import io, sys, tarfile

root, output = sys.argv[1:]

def owned_by_root(item):
    item.uid = item.gid = 0
    item.uname = item.gname = "root"
    return item

def without_control(item):
    if item.name == "./DEBIAN" or item.name.startswith("./DEBIAN/"):
        return None
    return owned_by_root(item)

def pack(folder, item_filter):
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode="w:gz", format=tarfile.GNU_FORMAT) as archive:
        archive.add(folder, arcname=".", filter=item_filter)
    return buffer.getvalue()

members = [
    ("debian-binary", b"2.0\n"),
    ("control.tar.gz", pack(root + "/DEBIAN", owned_by_root)),
    ("data.tar.gz", pack(root, without_control)),
]
with open(output, "wb") as deb:
    deb.write(b"!<arch>\n")
    for name, data in members:
        header = f"{name:<16}{0:<12}{0:<6}{0:<6}{'100644':<8}{len(data):<10}"
        deb.write(header.encode() + bytes([96, 10]) + data)
        if len(data) % 2:
            deb.write(b"\n")
EOF
ar -t "$OUTPUT"
