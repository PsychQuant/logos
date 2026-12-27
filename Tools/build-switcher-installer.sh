#!/bin/bash
# Local packaging only. Never launch the switcher or run the install action here.
# spectra-scenario: switcher-installer / Verify artifacts without distribution
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# != 1 || -z "$1" ]]; then
    echo "請指定 Developer ID Application 的憑證識別碼。CI 測試請用 -。" >&2
    exit 64
fi

build=(swift build -c release)
if ! xcrun metal --version >/dev/null 2>&1; then
    build+=(--build-system native)
fi
"${build[@]}" --product LogosBar
"${build[@]}" --product LogosBarInstaller
bin="$("${build[@]}" --show-bin-path)"

/usr/bin/python3 -I - "$bin" "$1" <<'PY'
import hashlib
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile

binaries, identity = Path(sys.argv[1]), sys.argv[2]
ci = identity == "-"
metadata = plistlib.loads(Path("LogosBar-Info.plist").read_bytes())
version = metadata["CFBundleShortVersionString"]
build = metadata["CFBundleVersion"]
if not re.fullmatch(r"(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}", version) or not re.fullmatch(r"[1-9][0-9]*", build):
    sys.exit("無效的版本或建置編號。")
if metadata["CFBundleIdentifier"] != "app.getlogos.logos.switch" or metadata["CFBundleExecutable"] != "LogosBar":
    sys.exit("Logos Switch 識別碼或主程式名稱不符。")
root = Path(".build/switcher-ci" if ci else ".build/switcher-release").absolute()
root.mkdir(exist_ok=True)
release = root / f"{version}-{build}"
if os.path.lexists(release):
    if not ci:
        sys.exit(f"保留已建置的 {release}，請為新內容使用新的建置編號。")
    release = root / (release.name + "-" + os.urandom(4).hex())

def run(*args, **kwargs):
    subprocess.run(args, check=True, **kwargs)

def assemble(bundle, info):
    contents = bundle / "Contents"
    for folder in ("Resources", "MacOS"):
        (contents / folder).mkdir(parents=True)
    (contents / "Info.plist").write_bytes(plistlib.dumps(info))
    run("/usr/bin/plutil", "-lint", contents / "Info.plist")
    shutil.copyfile("Resources/AppIcon.icns", contents / "Resources/AppIcon.icns")
    program = contents / "MacOS" / info["CFBundleExecutable"]
    shutil.copyfile(binaries / program.name, program)
    program.chmod(0o755)
    if subprocess.run(["/usr/bin/codesign", "-d", program], stderr=subprocess.DEVNULL).returncode == 0:
        run("/usr/bin/codesign", "--remove-signature", program)
    run("/usr/bin/xcrun", "strip", "-S", "-x", program)
    if b"/Users/" in program.read_bytes():
        sys.exit(f"{program.name} 含本機路徑，停止封裝。")

def sign(bundle):
    run("/usr/bin/codesign", "--force", "--options", "runtime", "--sign", identity,
        "--timestamp=none" if ci else "--timestamp", bundle)
    verify(bundle)

def verify(bundle):
    run("/usr/bin/codesign", "--verify", "--strict", "--deep", "--all-architectures", bundle)

with tempfile.TemporaryDirectory(prefix=".build-", dir=root) as scratch:
    staging = Path(scratch) / "artifacts"
    installer = staging / "安裝 Logos Switch.app"
    app = staging / "Logos Switch.app"
    assemble(app, metadata)
    resources = app / "Contents/Resources"
    run("/usr/bin/ditto", binaries / "SwiftTerm_SwiftTerm.bundle", resources / "SwiftTerm_SwiftTerm.bundle")
    shutil.copyfile(".build/checkouts/SwiftTerm/LICENSE", resources / "SwiftTerm-LICENSE")
    sign(app)
    wrapper = dict(metadata, CFBundleName=installer.stem, CFBundleDisplayName=installer.stem,
                   CFBundleIdentifier=metadata["CFBundleIdentifier"] + ".installer",
                   CFBundleExecutable="LogosBarInstaller", LSUIElement=True)
    assemble(installer, wrapper)
    helpers = installer / "Contents/Helpers"
    helpers.mkdir()
    run("/usr/bin/ditto", app, helpers / app.name)
    sign(installer)

    # Hash the final archives, then prove that both downloads contain the same signed app.
    outputs = [(installer, f"Install-Logos-Switch-{version}.zip"), (app, f"Logos-Switch-{version}.zip")]
    checksums = []
    unpacked = Path(scratch) / "unpacked"
    for bundle, name in outputs:
        archive = staging / name
        run("/usr/bin/ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", bundle, archive)
        checksums.append(f"{hashlib.sha256(archive.read_bytes()).hexdigest()}  {name}\n")
        run("/usr/bin/ditto", "-x", "-k", archive, unpacked)
        verify(unpacked / bundle.name)
    (staging / "SHA256SUMS").write_text("".join(checksums))
    run("/usr/bin/shasum", "-a", "256", "-c", "SHA256SUMS", cwd=staging)
    nested = unpacked / installer.name / "Contents/Helpers" / app.name
    verify(nested)
    # spectra-scenario: switcher-dock-access / Verify the app and installer roles
    for product in (unpacked / app.name, nested, unpacked / installer.name):
        info = plistlib.loads((product / "Contents/Info.plist").read_bytes())
        is_installer = product.name == installer.name
        if (info.get("LSUIElement", False) is not is_installer
                or info.get("LSBackgroundOnly", False) is not False
                or info.get("LSMultipleInstancesProhibited") is not True):
            sys.exit(f"{product.name} 的 Dock 或單一執行個體設定不符。")
        icon = product / "Contents/Resources/AppIcon.icns"
        if info.get("CFBundleIconFile") != "AppIcon" or not icon.read_bytes().startswith(b"icns"):
            sys.exit(f"{product.name} 缺少有效的應用程式圖示。")
    run("/usr/bin/diff", "-qr", unpacked / app.name, nested)
    checker = unpacked / installer.name / "Contents/MacOS/LogosBarInstaller"
    checked = subprocess.run([checker, "--verify-only"], timeout=45, stderr=subprocess.PIPE)
    if ci:
        if checked.returncode != 1:
            sys.exit("臨時簽章不應通過安裝程式的 Developer ID 驗證。")
    elif checked.returncode != 0:
        sys.exit(checked.stderr.decode(errors="replace") or "無法驗證安裝程式。")
    if os.path.lexists(release):
        sys.exit("建置期間已有相同版本，已停止。")
    staging.rename(release)
    print(("CI 驗證用，禁止發布" if ci else "本機簽章完成，尚未公證") + f"　{release}")
PY
