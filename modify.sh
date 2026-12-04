#!/bin/bash
set -e

echo "=== Step 1: Download tools ==="
curl -sL "https://raw.githubusercontent.com/iBotPeaches/Apktool/master/brickkit.jar" -o /tmp/apktool.jar
BUILD_TOOLS_URL="https://dl.google.com/android/repository/build-tools_r34-linux.zip"
curl -sL "$BUILD_TOOLS_URL" -o /tmp/build-tools.zip
unzip -q /tmp/build-tools.zip -d /tmp/android-sdk

APKTOOL_JAR=/tmp/apktool.jar
D8=$(find /tmp/android-sdk -name d8 -type f | head -1)
APKSIGNER=$(find /tmp/android-sdk -name apksigner -type f | head -1)
ZIPALIGN=$(find /tmp/android-sdk -name zipalign -type f | head -1)
WORK=/tmp/apk_work
APK="$GITHUB_WORKSPACE/24 - 云视听小电视哔哩哔哩TV版v1_7_9_.apk"
OUTPUT="$GITHUB_WORKSPACE/bili_tv_remote.apk"

echo "=== Step 2: Compile Java to dex ==="
curl -sL "https://repo1.maven.org/maven2/com/google/android/android/4.1.1.4/android-4.1.1.4.jar" -o /tmp/android.jar
ANDROID_JAR=/tmp/android.jar

# Create XmlPullParser stub
mkdir -p /tmp/stubsrc/org/xmlpull/v1
cat > /tmp/stubsrc/org/xmlpull/v1/XmlPullParser.java << 'STUB'
package org.xmlpull.v1;
public interface XmlPullParser {}
STUB
mkdir -p /tmp/stub/classes
javac --release 8 /tmp/stubsrc/org/xmlpull/v1/XmlPullParser.java -d /tmp/stub/classes 2>&1
cd /tmp/stub/classes && jar cf /tmp/stub.jar . 2>&1
cd /tmp

# Find javac
JAVAC=$(which javac 2>/dev/null || find /usr/lib/jvm /opt -name javac -type f 2>/dev/null | head -1)
mkdir -p /tmp/java_compile/classes
cp "$GITHUB_WORKSPACE/VirtualRemoteService.java" /tmp/java_compile/ 2>/dev/null || cp VirtualRemoteService.java /tmp/java_compile/
"$JAVAC" --release 8 -classpath "$ANDROID_JAR:/tmp/stub.jar" /tmp/java_compile/VirtualRemoteService.java -d /tmp/java_compile/classes 2>&1

# d8 compile to dex
mkdir -p /tmp/java_compile/out
cd /tmp/java_compile/classes && jar cf /tmp/classes.jar . 2>&1
"$D8" --output /tmp/java_compile/out --lib "$ANDROID_JAR" --min-api 27 /tmp/classes.jar 2>&1
DEX_SIZE=$(stat -c%s /tmp/java_compile/out/classes.dex 2>/dev/null || echo 0)
echo "Compiled dex: $DEX_SIZE bytes"
if [ "$DEX_SIZE" -lt 100 ]; then
    echo "ERROR: dex file too small or missing"
    exit 1
fi

echo "=== Step 3: Inject dex into APK ==="
cp "$APK" /tmp/original.apk
mkdir -p /tmp/apk_inject
cd /tmp/apk_inject
unzip -q /tmp/original.apk

# Add our new dex
cp /tmp/java_compile/out/classes.dex classes7.dex

# Modify AndroidManifest.xml to add service
python3 -c "
import re
with open('AndroidManifest.xml', 'r') as f:
    content = f.read()

service_xml = '''        <service
            android:name=\"com.xiaodianshi.tv.yst.VirtualRemoteService\"
            android:exported=\"true\"
            android:enabled=\"true\">
            <intent-filter>
                <action android:name=\"com.xiaodianshi.tv.yst.action.SHOW_REMOTE\" />
                <action android:name=\"com.xiaodianshi.tv.yst.action.HIDE_REMOTE\" />
            </intent-filter>
        </service>'''

if 'VirtualRemoteService' not in content:
    content = content.replace('</application>', service_xml + '\n    </application>')
    with open('AndroidManifest.xml', 'w') as f:
        f.write(content)
    print('Service added to manifest')
else:
    print('Service already in manifest')
"

# Rebuild APK
cd /tmp/apk_inject
rm -f ../modified.apk
zip -r ../modified.apk . -x "*.DS_Store" 2>&1 | tail -3

echo "=== Step 4: Zipalign + Sign ==="
"$ZIPALIGN" -f 4 ../modified.apk ../aligned.apk 2>&1
"$APKSIGNER" sign --ks /tmp/debug.keystore --ks-pass pass:android --ks-key-alias androiddebugkey --key-pass pass:android --out "$OUTPUT" ../aligned.apk 2>&1

# Generate debug keystore if not exists
if [ ! -f /tmp/debug.keystore ]; then
    keytool -genkeypair -v -keystore /tmp/debug.keystore -storepass android -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" 2>&1
    "$APKSIGNER" sign --ks /tmp/debug.keystore --ks-pass pass:android --ks-key-alias androiddebugkey --key-pass pass:android --out "$OUTPUT" ../aligned.apk 2>&1
fi

echo "=== Done ==="
ls -lh "$OUTPUT"
