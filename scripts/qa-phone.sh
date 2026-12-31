#!/usr/bin/env bash
# Runs these tests on a test phone:
# - the QA test (app/integration_test/qa_test.dart);
# - a trip with the phone's own guide (trip_test.dart);
# - the trip on a car's screen (TripCarScreenTest.kt);
# - a report of where the phone is, without a screen (PlaceWorkerTest.kt).
# The phone is an Android emulator that this script makes, starts and stops.
# Needs Flutter, the Android SDK in ANDROID_HOME, and a machine with KVM
# (/dev/kvm).
#   scripts/qa-phone.sh
set -euo pipefail

phone_name="qa-phone"
# The emulator listens on the port in this name.
phone_serial="emulator-5554"
system_image="system-images;android-35;google_apis;x86_64"
# The one that Flutter's Gradle plugin asks for. Gradle would download it with a
# single try. After a Flutter upgrade, take the version from FlutterExtension.kt.
ndk="ndk;28.2.13676358"
sdk_tools="$ANDROID_HOME/cmdline-tools/latest/bin"
adb="$ANDROID_HOME/platform-tools/adb"
boot_timeout_seconds=600
# With the usual 2560, Android ran low on memory while starting.
phone_memory_megabytes=4096
app_id="io.github.kevin_the_llm.kevinmaps"
# A good run of one test takes less than two minutes.
test_timeout_seconds=600
# Without this, avdmanager and the emulator can look in different folders.
export ANDROID_AVD_HOME="$HOME/.android/avd"

download_phone_software() {
  # sdkmanager asks about each license. "yes" ends with an error once
  # sdkmanager stops reading, so pipefail must not see it.
  (yes || true) | "$sdk_tools/sdkmanager" --install emulator platform-tools "$system_image" "$ndk" > /dev/null
}

# Google's server sometimes cuts a download short.
install_phone_software() {
  local try
  for try in 1 2 3; do
    if download_phone_software; then
      return
    fi
    echo "Download $try of the test phone's software failed." >&2
    sleep 5
  done
  exit 1
}

make_phone() {
  mkdir -p "$ANDROID_AVD_HOME"
  # "no" answers its question about a custom hardware profile.
  echo no | "$sdk_tools/avdmanager" create avd --force \
    --name "$phone_name" --package "$system_image" --device pixel_6
}

start_phone() {
  "$ANDROID_HOME/emulator/emulator" -avd "$phone_name" -port 5554 \
    -memory "$phone_memory_megabytes" \
    -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect &
  emulator_pid=$!
  trap stop_phone EXIT
}

stop_phone() {
  # The emulator may already be gone, which must not hide the test's result.
  kill "$emulator_pid" 2> /dev/null || true
}

wait_until_phone_is_ready() {
  local deadline=$((SECONDS + boot_timeout_seconds))
  local boot_completed=""
  while [ "$boot_completed" != "1" ]; do
    if ! kill -0 "$emulator_pid" 2> /dev/null; then
      echo "The test phone stopped while starting." >&2
      exit 1
    fi
    if [ "$SECONDS" -ge "$deadline" ]; then
      echo "The test phone did not start in $boot_timeout_seconds seconds." >&2
      exit 1
    fi
    sleep 2
    # adb fails until the phone answers.
    boot_completed=$("$adb" -s "$phone_serial" shell getprop sys.boot_completed 2> /dev/null || true)
  done
}

# Why Android ended the app, if it did. Flutter only says that the app is gone.
print_phone_log() {
  echo "The end of the test phone's log:"
  "$adb" -s "$phone_serial" logcat -d -b main,system,crash -s \
    ActivityManager:I AndroidRuntime:E DEBUG:F adbd:I flutter:I lowmemorykiller:I | tail -n 200 || true
  echo "What the map library said:"
  "$adb" -s "$phone_serial" logcat -d | grep -i mbgl | tail -n 100 || true
  echo "What the phone knows about its place:"
  "$adb" -s "$phone_serial" shell dumpsys location | head -n 150 || true
}

# Puts the phone at the start of the route in short_route.dart, and lets the app
# see it. Nobody is there to answer the app's own question.
stand_at_the_start_of_the_trip() {
  local latitude longitude
  latitude=$(awk '/^const startLatitude/ { print $4 }' integration_test/short_route.dart)
  longitude=$(awk '/^const startLongitude/ { print $4 }' integration_test/short_route.dart)
  "$adb" -s "$phone_serial" emu geo fix "${longitude%;}" "${latitude%;}"
  "$adb" -s "$phone_serial" install -g build/app/outputs/flutter-apk/app-debug.apk
}

# What each thread of a frozen app waits for. Only the phone's root user may ask.
print_app_threads() {
  local app_process
  "$adb" -s "$phone_serial" root || true
  "$adb" -s "$phone_serial" wait-for-device
  app_process=$("$adb" -s "$phone_serial" shell pidof "$app_id" || true)
  if [ -z "$app_process" ]; then
    echo "The app does not run."
    return
  fi
  echo "The app's Java threads:"
  "$adb" -s "$phone_serial" shell debuggerd -j "$app_process" || true
  echo "The app's native threads:"
  "$adb" -s "$phone_serial" shell debuggerd -b "$app_process" || true
}

run_test_on_phone() {
  local result=0
  # KILL, because Flutter would close the app when it is asked to stop.
  timeout --signal=KILL "$test_timeout_seconds" flutter test "$1" --device-id "$phone_serial" || result=$?
  if [ "$result" -eq 0 ]; then
    return
  fi
  print_phone_log
  # 137 means killed. Then nothing else says what the app waits for.
  if [ "$result" -eq 137 ]; then
    echo "The test took more than $test_timeout_seconds seconds."
    print_app_threads
  fi
  exit 1
}

# What Android Auto would show, and a report of the place. Gradle takes the app
# off the phone afterwards, so this comes last.
test_without_a_screen() {
  if ! android/gradlew --project-dir android app:connectedDebugAndroidTest -Ptarget-platform=android-x64; then
    print_phone_log
    exit 1
  fi
}

main() {
  cd "$(dirname "$0")/.."
  if [ ! -f app/integration_test/qa_test.dart ]; then
    echo "No app/integration_test/qa_test.dart yet: nothing to test."
    exit 0
  fi
  install_phone_software
  make_phone

  cd app
  flutter pub get --enforce-lockfile
  # Built before the phone starts: the first Gradle build is slow, and the
  # test's own time limit would count it.
  flutter build apk --debug --target-platform android-x64

  start_phone
  wait_until_phone_is_ready
  run_test_on_phone integration_test/qa_test.dart
  stand_at_the_start_of_the_trip
  run_test_on_phone integration_test/trip_test.dart
  test_without_a_screen
}

main "$@"
