import glob, os, pathlib, re, shutil, subprocess
main = pathlib.Path('android/app/src/main')
m = main / 'AndroidManifest.xml'
t = m.read_text()
if 'MANAGE_EXTERNAL' not in t:
    perms = ''.join(f'<uses-permission android:name="android.permission.{p}"/>\n' for p in
        ['MANAGE_EXTERNAL_STORAGE', 'READ_EXTERNAL_STORAGE', 'WRITE_EXTERNAL_STORAGE'])
    t = t.replace('<application', perms + '<application android:requestLegacyExternalStorage="true"')
    t = re.sub(r'android:label="[^"]*"', 'android:label="Rigid"', t)
    m.write_text(t)
for f in glob.glob(str(main / 'res/mipmap-*/ic_launcher.png')):
    shutil.copy('assets/icon.png', f)
ndk = os.environ.get('ANDROID_NDK_HOME') or os.environ['ANDROID_NDK_LATEST_HOME']
out = main / 'jniLibs/arm64-v8a'
out.mkdir(parents=True, exist_ok=True)
subprocess.check_call([f'{ndk}/toolchains/llvm/prebuilt/linux-x86_64/bin/aarch64-linux-android24-clang',
    '-shared', '-fPIC', '-O2', '-Wl,-z,max-page-size=16384', 'native/rigid.c', '-o', str(out / 'librigid.so')])
g = pathlib.Path('android/app/build.gradle.kts')
g.write_text(g.read_text().replace('flutter.ndkVersion', '"27.0.12077973"'))
