#!/usr/bin/env bash
# تجهيز مشروع أندرويد حول الشيفرة الموجودة (مرة واحدة). يتطلب Flutter 3.22+ مثبّتًا (flutter doctor يمر).
set -euo pipefail
cd "$(dirname "$0")"
command -v flutter >/dev/null || { echo "Flutter غير مثبّت. ثبّته من https://docs.flutter.dev/get-started/install"; exit 1; }
if [ ! -d android ]; then
  flutter create --org iq.darb --project-name partner --platforms android .
fi
rm -f test/widget_test.dart # اختبار افتراضي يولّده flutter create ولا يخص التطبيق
cp android_overlay/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
cp -r android_overlay/res/. android/app/src/main/res/
# flutter_secure_storage يحتاج minSdk 23 على الأقل
for f in android/app/build.gradle android/app/build.gradle.kts; do
  [ -f "$f" ] || continue
  sed -i -E 's/minSdk(Version)?\s*=?\s*flutter\.minSdkVersion/minSdk = 23/; s/minSdkVersion\s+flutter\.minSdkVersion/minSdkVersion 23/' "$f"
done
flutter pub get
flutter analyze || true
echo
echo "ملاحظة: الإشعارات الفورية اختيارية، وخطوتها في README (flutterfire configure)."
echo "جاهز. للتجربة على هاتف موصول:  flutter run"
echo "لبناء ملف التثبيت:           flutter build apk --release   (الناتج: build/app/outputs/flutter-apk/app-release.apk)"
