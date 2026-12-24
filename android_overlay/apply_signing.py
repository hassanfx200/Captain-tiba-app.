#!/usr/bin/env python3
"""يربط توقيع الإصدار (release) بمفتاح الرفع من android/key.properties. يُستدعى في بناء AAB فقط."""
import pathlib, re, sys

kts = pathlib.Path('android/app/build.gradle.kts')
grv = pathlib.Path('android/app/build.gradle')
if kts.exists():
    s = kts.read_text()
    if 'keystoreProperties' in s:
        sys.exit(0)
    head = 'import java.util.Properties\nimport java.io.FileInputStream\n\nval keystoreProperties = Properties().apply {\n    val f = rootProject.file("key.properties")\n    if (f.exists()) load(FileInputStream(f))\n}\n\n'
    sc = '''    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = file(keystoreProperties["storeFile"] as String)
            storePassword = keystoreProperties["storePassword"] as String
        }
    }
'''
    s = re.sub(r'(\n\s*buildTypes\s*\{)', '\n' + sc + r'\1', s, count=1)
    s = s.replace('signingConfigs.getByName("debug")', 'signingConfigs.getByName("release")')
    kts.write_text(head + s)
elif grv.exists():
    s = grv.read_text()
    if 'keystoreProperties' in s:
        sys.exit(0)
    head = "def keystoreProperties = new Properties()\ndef kf = rootProject.file('key.properties')\nif (kf.exists()) { keystoreProperties.load(new FileInputStream(kf)) }\n\n"
    sc = '''    signingConfigs {
        release {
            keyAlias keystoreProperties['keyAlias']
            keyPassword keystoreProperties['keyPassword']
            storeFile keystoreProperties['storeFile'] ? file(keystoreProperties['storeFile']) : null
            storePassword keystoreProperties['storePassword']
        }
    }
'''
    s = re.sub(r'(\n\s*buildTypes\s*\{)', '\n' + sc + r'\1', s, count=1)
    s = s.replace('signingConfig signingConfigs.debug', 'signingConfig signingConfigs.release')
    grv.write_text(head + s)
else:
    sys.exit('لم أجد build.gradle')
print('تم ربط التوقيع')
