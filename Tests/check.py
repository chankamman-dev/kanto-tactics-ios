import sys, zipfile, plistlib, struct, hashlib, pathlib
path = pathlib.Path(sys.argv[1])
root = "Payload/KantoTactics.app/"
with zipfile.ZipFile(path) as z:
    assert z.testzip() is None
    info = plistlib.loads(z.read(root + 'Info.plist'))
    for k in ['CFBundleIdentifier', 'CFBundleShortVersionString', 'CFBundleVersion','DTSDKName','MinimumOSVersion','UISupportedInterfaceOrientations']:
        print(k, info[k])
    assert len(set(info['UISupportedInterfaceOrientations'])) == 4
    assert not info.get("UIRequiresFullScreen") and "UIApplicationSceneManifest" in info
    assert info["CFBundleIdentifier"] == "com.kantotactics.app"
    assert 'window.__duoResize' in z.read(root+"Viewport.js").decode()
    assert not any('fixture/' in file or 'mobileprovision' in file for file in z.namelist())
    code = z.read(root+info['CFBundleExecutable'])
    magic, cpu, _, _, ncmds = struct.unpack_from('<5I', code)
    assert magic == 0xfeedfacf and cpu == 0x100000c
    off, sdk = 32, None
    for _ in range(ncmds):
        cmd,size = struct.unpack_from('<II',code,off)
        if cmd == 0x32:
            platform, minimum, sdk = struct.unpack_from('<III',code,off+8)
            assert platform == 2
        off += size
    assert sdk and sdk >= 0x1b0100
    version = f'{sdk >> 16}.{(sdk>>8)&255}'
    assert info['DTSDKName'].startswith("iphoneos"+version)
    print("arm64 LC_BUILD_VERSION SDK",version, "entries",len(z.namelist()))
print("SHA256",hashlib.sha256(path.read_bytes()).hexdigest())
