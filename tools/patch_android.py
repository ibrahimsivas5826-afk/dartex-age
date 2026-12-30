"""flutter create ile oluşan android klasörünü oyuna göre düzenler (yayın ve deneme derlemesi ortak)."""
import pathlib
import re
import shutil

root = pathlib.Path(__file__).resolve().parent.parent
app = root / "android/app"
res = app / "src/main/res"
for d in ("mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"):
    shutil.copy(root / f"assets/icon/mipmap-{d}/ic_launcher.png", res / f"mipmap-{d}/ic_launcher.png")

mf = app / "src/main/AndroidManifest.xml"
m = mf.read_text()
m = re.sub(r'android:label="[^"]*"', 'android:label="Dartex Age"', m, count=1)
head = """<uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>
    <uses-permission android:name="android.permission.UPDATE_PACKAGES_WITHOUT_USER_ACTION"/>
    <queries><intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent></queries>
    <application"""
assert m.count("<application") == 1
m = m.replace("<application", head, 1)
tail = """        <receiver android:name=".UpdateReceiver" android:exported="false"/>
        <provider android:name="androidx.core.content.FileProvider" android:authorities="com.dartex.ilk_nesil.updates" android:exported="false" android:grantUriPermissions="true">
            <meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/update_paths"/>
        </provider>
    </application>"""
assert m.count("</application>") == 1
m = m.replace("</application>", tail, 1)
mf.write_text(m)
(res / "xml").mkdir(exist_ok=True)
(res / "xml/update_paths.xml").write_text('<?xml version="1.0" encoding="utf-8"?>\n<paths><cache-path name="updates" path="."/></paths>\n')

kdir = next(app.glob("src/main/kotlin/**/MainActivity.kt")).parent
for f in (root / "android_extra").glob("*.kt"):
    shutil.copy(f, kdir / f.name)
print("android hazir:", kdir)
