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

echo "=== Step 3: Compile Java to dex ==="
# Find build tools d8
ANDROID_HOME="${ANDROID_HOME:-/opt/android-sdk}"
D8="${ANDROID_HOME}/build-tools/34.0.0/d8"
if [ ! -f "$D8" ]; then
    D8=$(find "$ANDROID_HOME" -name d8 -type f 2>/dev/null | head -1)
fi
if [ ! -f "$D8" ]; then
    echo "d8 not found, trying baksmali approach"
    # Use apktool's smali/baksmali from apktool jar
    java -jar /tmp/apktool.jar --version
fi

# Compile Java to dex using d8
mkdir -p /tmp/java_compile
cp VirtualRemoteService.java /tmp/java_compile/
"$D8" --output /tmp/java_compile/out.dex /tmp/java_compile/VirtualRemoteService.java 2>&1 || {
    echo "d8 failed, trying alternative..."
    # Try using kotlinc or javac + d8
    javac -source 8 -target 8 -bootclasspath "${ANDROID_HOME}/platforms/android-34/android.jar" /tmp/java_compile/VirtualRemoteService.java -d /tmp/java_compile/classes 2>&1
    "$D8" --output /tmp/java_compile/out.dex /tmp/java_compile/classes 2>&1
}

echo "=== Step 4: Convert dex to smali ==="
# Use baksmali from apktool
java -jar /tmp/apktool.jar --help > /dev/null 2>&1
# apktool includes baksmali, use it via smali/baksmali commands
# Actually, let's use the baksmali jar directly
curl -sL "https://github.com/JakeWharton/baksmali/releases/download/2.5.2/baksmali-2.5.2.jar" -o /tmp/baksmali.jar 2>/dev/null || true

if [ -f /tmp/baksmali.jar ]; then
    java -jar /tmp/baksmali.jar d /tmp/java_compile/out.dex -o /tmp/java_compile/smali_out 2>&1
else
    echo "baksmali not available, using apktool's built-in"
    # Use apktool to decompile the dex
    java -jar /tmp/apktool.jar d /tmp/java_compile/out.dex -o /tmp/java_compile/smali_out -f -s 2>&1 || true
fi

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
