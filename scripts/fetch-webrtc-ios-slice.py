#!/usr/bin/env python3
"""Put the iPhone slice of LiveKit's WebRTC build in Frameworks/ (6 MB instead of the full 687 MB archive).

Only the needed entries are read, with range requests. The result is checked against
scripts/webrtc-ios-slice.sha256, recorded from the pinned release (use --record after changing VERSION).
"""
import concurrent.futures
import hashlib
import io
import pathlib
import plistlib
import shutil
import sys
import urllib.request
import zipfile

VERSION = "150.7871.10"
URL = f"https://github.com/livekit/webrtc-xcframework/releases/download/{VERSION}/LiveKitWebRTC.xcframework.zip"
ROOT = pathlib.Path(__file__).resolve().parent.parent
TARGET = ROOT / "Frameworks"
CHECKSUMS = pathlib.Path(__file__).with_name("webrtc-ios-slice.sha256")
BLOCK = 1 << 20


class RemoteFile(io.RawIOBase):
    def __init__(self, url):
        with urllib.request.urlopen(urllib.request.Request(url, method="HEAD"), timeout=60) as response:
            self.url, self.size = response.url, int(response.headers["Content-Length"])
        self.position, self.blocks = 0, {}

    def readable(self):
        return True

    def seekable(self):
        return True

    def tell(self):
        return self.position

    def seek(self, offset, whence=0):
        self.position = offset + (0, self.position, self.size)[whence]
        return self.position

    def fetch(self, block):
        start, end = block * BLOCK, min(self.size, (block + 1) * BLOCK) - 1
        for attempt in range(5):
            try:
                request = urllib.request.Request(self.url, headers={"Range": f"bytes={start}-{end}"})
                with urllib.request.urlopen(request, timeout=60) as response:
                    data = response.read()
                if len(data) == end - start + 1:
                    return data
            except OSError as error:
                print(f"retry {attempt + 1}: {error}", file=sys.stderr)
        raise SystemExit("Download failed.")

    def preload(self, start, end):
        missing = [b for b in range(start // BLOCK, end // BLOCK + 1) if b not in self.blocks]
        with concurrent.futures.ThreadPoolExecutor(8) as pool:
            self.blocks.update(zip(missing, pool.map(self.fetch, missing)))

    def read(self, count=-1):
        remaining = self.size - self.position
        count = remaining if count < 0 else min(count, remaining)
        if count <= 0:
            return b""
        first, last = self.position // BLOCK, (self.position + count - 1) // BLOCK
        self.preload(self.position, self.position + count - 1)
        data = b"".join(self.blocks[b] for b in range(first, last + 1))
        start = self.position - first * BLOCK
        self.position += count
        return data[start:start + count]


def wanted(name):
    if name.endswith("/") or "dSYM" in name:
        return False
    return "/ios-arm64/" in name or name.endswith(".xcframework/LICENSE")


def main():
    remote = RemoteFile(URL)
    archive = zipfile.ZipFile(remote)
    files = {}
    for entry in (e for e in archive.infolist() if wanted(e.filename)):
        if ".." in pathlib.PurePosixPath(entry.filename).parts or entry.filename.startswith("/"):
            raise SystemExit("Unsafe path in archive.")
        remote.preload(entry.header_offset, min(remote.size - 1, entry.header_offset + entry.compress_size + 4096))
        files[entry.filename] = archive.read(entry)
    listing = "".join(f"{hashlib.sha256(files[n]).hexdigest()}  {n}\n" for n in sorted(files))
    if "--record" in sys.argv:
        CHECKSUMS.write_text(listing)
    elif listing != CHECKSUMS.read_text():
        raise SystemExit("Checksums do not match the pinned release; nothing was installed.")

    framework = TARGET / "LiveKitWebRTC.xcframework"
    shutil.rmtree(framework, ignore_errors=True)
    for name, data in files.items():
        path = TARGET / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    (framework / "Info.plist").write_bytes(plistlib.dumps({
        "AvailableLibraries": [{
            "BinaryPath": "LiveKitWebRTC.framework/LiveKitWebRTC", "LibraryIdentifier": "ios-arm64",
            "LibraryPath": "LiveKitWebRTC.framework", "SupportedArchitectures": ["arm64"], "SupportedPlatform": "ios",
        }],
        "CFBundlePackageType": "XFWK", "XCFrameworkFormatVersion": "1.0",
    }))
    print(f"WebRTC {VERSION}: {len(files)} files in {framework.relative_to(ROOT)}")


main()
