#!/bin/bash
set -e

APK="$1"
OUTPUT="$2"
WORK="/tmp/apk_work"
SRC="$WORK/decoded"

echo "=== Step 1: Download tools ==="
curl -sL "https://github.com/iBotPeaches/Apktool/releases/download/v2.9.3/apktool_2.9.3.jar" -o /tmp/apktool.jar
curl -sL "https://github.com/iBotPeaches/Apktool/releases/download/v2.9.3/apktool_2.9.3.jar" -o /tmp/apktool.jar  # already downloaded

echo "=== Step 2: Decompile ==="
java -jar /tmp/apktool.jar d "$APK" -o "$SRC" -f

echo "=== Step 3: Download android.jar + Compile Java ==="
# Download android.jar from Maven (reliable, small)
curl -sL "https://repo1.maven.org/maven2/com/google/android/android/4.1.1.4/android-4.1.1.4.jar" -o /tmp/android.jar
ANDROID_JAR=/tmp/android.jar
echo "android.jar size: $(stat -c%s $ANDROID_JAR 2>/dev/null || echo 0) bytes"

# Create stub for missing XmlPullParser (transitive dep from LayoutInflater)
mkdir -p /tmp/stubsrc/org/xmlpull/v1
cat > /tmp/stubsrc/org/xmlpull/v1/XmlPullParser.java << 'STUB'
package org.xmlpull.v1;
public interface XmlPullParser {
    int START_DOCUMENT = 0;
    int END_DOCUMENT = 1;
    int START_TAG = 2;
    int END_TAG = 3;
    int TEXT = 4;
}
STUB
mkdir -p /tmp/stub/classes
javac --release 8 /tmp/stubsrc/org/xmlpull/v1/XmlPullParser.java -d /tmp/stub/classes 2>&1
# Create stub jar
cd /tmp/stub/classes && jar cf /tmp/stub.jar org/xmlpull/v1/XmlPullParser.class 2>&1
cd /tmp

D8=$(find /tmp/android-sdk -name d8 -type f 2>/dev/null | head -1)

# Find javac from setup-java's JDK installation
JAVAC=$(which javac 2>/dev/null)
if [ -z "$JAVAC" ]; then
    JAVAC=$(find /usr/lib/jvm -name javac -type f 2>/dev/null | head -1)
fi
if [ -z "$JAVAC" ]; then
    JAVAC=$(find /opt -name javac -type f 2>/dev/null | head -1)
fi
echo "Using javac: $JAVAC"

mkdir -p /tmp/java_compile/classes
cp "$GITHUB_WORKSPACE/VirtualRemoteService.java" /tmp/java_compile/ 2>/dev/null || cp VirtualRemoteService.java /tmp/java_compile/ 2>/dev/null || true

# javac compile (android.jar + stub.jar for missing classes)
"$JAVAC" --release 8 -classpath "$ANDROID_JAR:/tmp/stub.jar" /tmp/java_compile/VirtualRemoteService.java -d /tmp/java_compile/classes 2>&1

# d8 compile .class to .dex (pass .jar, specify min-api for Android 8.1)
mkdir -p /tmp/java_compile/out
cd /tmp/java_compile/classes && jar cf /tmp/classes.jar . 2>&1
"$D8" --output /tmp/java_compile/out --lib "$ANDROID_JAR" --min-api 27 /tmp/classes.jar 2>&1
echo "dex file size: $(stat -c%s /tmp/java_compile/out/classes.dex 2>/dev/null || echo 'NOT FOUND')"

echo "=== Step 4: Convert dex to smali ==="
java -jar /tmp/apktool.jar d /tmp/java_compile/out/classes.dex -o /tmp/java_compile/smali_out -f 2>&1 || {
    echo "apktool baksmali failed"
    java -cp /tmp/apktool.jar org.jf.baksmali.Main d /tmp/java_compile/out/classes.dex -o /tmp/java_compile/smali_out 2>&1
}

echo "=== Step 5: Copy smali to source ==="
mkdir -p "$SRC/smali/com/xiaodianshi/tv/yst"
cp -r /tmp/java_compile/smali_out/com/xiaodianshi/tv/yst/VirtualRemoteService*.smali "$SRC/smali/com/xiaodianshi/tv/yst/" 2>/dev/null || {
    echo "smali copy failed, trying direct dex injection"
    # Fallback: just add the dex file directly
    cp /tmp/java_compile/out.dex "$SRC/classes7.dex"
}

echo "=== Step 6: Add layout XML ==="
mkdir -p "$SRC/res/layout"
cat > "$SRC/res/layout/remote_control.xml" << 'XML_EOF'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:layout_width="wrap_content"
    android:layout_height="wrap_content"
    android:orientation="horizontal"
    android:gravity="center"
    android:padding="8dp"
    android:background="#99000000">

    <LinearLayout
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:orientation="vertical"
        android:layout_marginEnd="4dp">

        <Button
            android:id="@+id/btn_up"
            android:layout_width="48dp"
            android:layout_height="48dp"
            android:text="▲"
            android:textSize="20sp"
            android:layout_margin="2dp" />

        <LinearLayout
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:orientation="horizontal">

            <Button
                android:id="@+id/btn_left"
                android:layout_width="48dp"
                android:layout_height="48dp"
                android:text="◀"
                android:textSize="20sp"
                android:layout_margin="2dp" />

            <Button
                android:id="@+id/btn_enter"
                android:layout_width="48dp"
                android:layout_height="48dp"
                android:text="OK"
                android:textSize="16sp"
                android:layout_margin="2dp" />

            <Button
                android:id="@+id/btn_right"
                android:layout_width="48dp"
                android:layout_height="48dp"
                android:text="▶"
                android:textSize="20sp"
                android:layout_margin="2dp" />
        </LinearLayout>

        <Button
            android:id="@+id/btn_down"
            android:layout_width="48dp"
            android:layout_height="48dp"
            android:text="▼"
            android:textSize="20sp"
            android:layout_margin="2dp" />
    </LinearLayout>

    <Button
        android:id="@+id/btn_back"
        android:layout_width="48dp"
        android:layout_height="48dp"
        android:text="◀"
        android:textSize="16sp"
        android:layout_margin="2dp" />
</LinearLayout>
XML_EOF

echo "=== Step 7: Modify AndroidManifest.xml ==="
# Add VirtualRemoteService to manifest
sed -i 's/<\/application>/    <service android:name="com.xiaodianshi.tv.yst.VirtualRemoteService" android:exported="true" android:permission="android.permission.SYSTEM_ALERT_WINDOW" \/>\n  <\/application>/' "$SRC/AndroidManifest.xml"

echo "=== Step 8: Recompile ==="
java -jar /tmp/apktool.jar b "$SRC" -o "$WORK/unsigned.apk" -f

echo "=== Step 9: Sign ==="
# Download apksigner
APKSIGNER="${ANDROID_HOME}/build-ters/34.0.0/apksigner"
APKSIGNER=$(find "$ANDROID_HOME" -name apksigner -type f 2>/dev/null | head -1)

if [ -f "$APKSIGNER" ]; then
    # Generate debug keystore if not exists
    if [ ! -f /tmp/debug.keystore ]; then
        keytool -genkeypair -v -keystore /tmp/debug.keystore -storepass android -alias androiddebugkey -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" 2>/dev/null
    fi
    "$APKSIGNER" sign --ks /tmp/debug.keystore --ks-pass pass:android --out "$OUTPUT" "$WORK/unsigned.apk" 2>&1
else
    echo "apksigner not found, trying jarsigner"
    jarsigner -keystore /tmp/debug.keystore -storepass android -keypass android "$WORK/unsigned.apk" androiddebugkey 2>&1
    cp "$WORK/unsigned.apk" "$OUTPUT"
fi

echo "=== Done: $OUTPUT ==="
ls -la "$OUTPUT"
