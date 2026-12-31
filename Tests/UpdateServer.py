# SPDX-License-Identifier: GPL-3.0-only
"""Exercise the real updater on a disposable bundle. Serve only the two fixtures."""
import http.server
import plistlib
import subprocess
import sys
import threading
import time
import uuid
from pathlib import Path

work, sparkle = map(Path, sys.argv[1:])
app = work / "UpdateTest.app"
binary = app / "Contents/MacOS/UpdateTest"
info = app / "Contents/Info.plist"
feed = work / "feed"
feed.mkdir()
image = feed / "test.dmg"
xml = feed / "appcast.xml"
hits = []


class Server(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        hits.append(self.path)
        file = {"/appcast.xml": xml, "/test.dmg": image}.get(self.path)
        if not file:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", "application/xml" if file == xml else "application/octet-stream")
        self.send_header("Content-Length", str(file.stat().st_size))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(file.read_bytes())


def run(*args):
    subprocess.run(args, check=True, timeout=60)


def sign(bundle, build):
    props["CFBundleVersion"] = str(build)
    props["CFBundleShortVersionString"] = "0.2." + str(build - 2)
    (bundle / "Contents/Info.plist").write_bytes(plistlib.dumps(props))
    run("codesign", "-f", "-s", "-", bundle)


def check(mode, expected):
    hits.clear()
    run(binary, mode)
    assert hits == expected, (mode, hits)


with http.server.HTTPServer(("127.0.0.1", 0), Server) as server:
    base = "http://127.0.0.1:%s/" % server.server_port
    props = plistlib.loads(Path("Info.plist").read_bytes())
    props.pop("CFBundleIconFile")
    props.update(CFBundleIdentifier="io.github.jonsonyuyi.MacLaunchpad.update-test." + uuid.uuid4().hex,
                 CFBundleName="UpdateTest", CFBundleDisplayName="UpdateTest", CFBundleExecutable="UpdateTest",
                 SUFeedURL=base + xml.name, SUPublicEDKey=(work / "public").read_text())
    sign(app, 17)
    target = work / "disk/UpdateTest.app"
    run("ditto", app, target)
    sign(target, 18)
    run("hdiutil", "create", "-quiet", "-fs", "HFS+", "-srcfolder", target.parent, image)
    run(sparkle / "bin/generate_appcast", "--ed-key-file", work / "private",
        "--maximum-deltas", "0", "--download-url-prefix", base, feed)
    (work / "private").unlink()
    valid = xml.read_bytes()
    assert props["CFBundleIdentifier"].encode() in valid and b"sparkle:edSignature" in valid
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        check("select", [])
        check("never", [])
        check("manual", ["/appcast.xml"])
        check("notify", ["/appcast.xml"])
        xml.write_bytes(valid.replace(b"0.2.16", b"0.2.19"))
        assert xml.read_bytes() != valid
        check("reject", ["/appcast.xml"])
        xml.write_bytes(valid)
        check("automatic", ["/appcast.xml", "/test.dmg"])
        for _ in range(450):
            if info.exists() and plistlib.loads(info.read_bytes())["CFBundleVersion"] == "18":
                break
            time.sleep(0.1)
        else:
            raise AssertionError("Automatic update did not install on quit")
        run("codesign", "--verify", "--deep", "--strict", app)
        check("installed", [])
        print("PASS isolated signed DMG upgraded build 17 to 18 on quit")
    finally:
        run(binary, "reset")
        server.shutdown()
