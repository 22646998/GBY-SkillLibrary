"""Export only the project, reviewed resources, documentation and tests."""
import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import re
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
PROJECT = "GBYSkillLibrary.xcodeproj/project.pbxproj"


def inputs():
    yield from (
        ".gitignore", "Info.plist", "LICENSE", "README.md", "test.sh", PROJECT,
        "docs/screenshots/README.md", "docs/screenshots/overview.png", "docs/screenshots/usage.png", "docs/screenshots/prompts.png",
        "Tests/Verify.swift", "Tools/package_source.py", "Resources/Guide.json",
        "Resources/LibraryBrand.svg", "Resources/UsageCopy.png", "Resources/GBY.icns",
        "Resources/GBY.icon/icon.json", "Resources/GBY.icon/Assets/G.png",
        "Resources/Kubai/LICENSE-ICONS", "Resources/Kubai/catalog.json",
        "Resources/Kubai/index.json", "Resources/Thiings/README.txt",
    )
    project = (ROOT / PROJECT).read_text(encoding="utf-8")
    vendor = "Vendor/KubaiIcons"
    for item in ["Package.swift", "LICENSE", "THIRD-PARTY-NOTICES.txt", "README.md",
                 "Tests/KubaiIconsTests/DuotoneTests.swift", "Tests/KubaiIconsTests/LineTests.swift",
                 "Sources/KubaiIcons/Resources/duotone.json.deflate", "Sources/KubaiIcons/Resources/line.json.deflate"]:
        yield f"{vendor}/{item}"
    for source in (ROOT / vendor / "Sources/KubaiIcons").glob("*.swift"):
        yield str(source.relative_to(ROOT))
    yield from re.findall(r'path = "(Sources/[A-Za-z0-9_-]+\.swift)";', project)
    directory = ROOT / "Resources/Kubai"
    catalog = json.loads((directory / "catalog.json").read_bytes())
    index = json.loads((directory / "index.json").read_bytes())
    for item in catalog:
        yield "Resources/Kubai/" + item["id"] + ".png"
    for name in set(index["skills"].values()) | set(index["sidebar"].values()):
        yield "Resources/KubaiSVG/" + name + ".svg"


def export():
    version = plistlib.loads((ROOT / "Info.plist").read_bytes())["CFBundleShortVersionString"]
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise ValueError("Unexpected app version")
    label = "GBYSkillLibrary-" + version
    dist = ROOT / "dist"
    dist.mkdir(exist_ok=True)
    target = dist / (label + "-source.zip")
    with TemporaryDirectory(dir=dist) as temp:
        result = Path(temp) / target.name
        with ZipFile(result, "w") as archive:
            for name in sorted(set(inputs())):
                path = ROOT / name
                if ".." in PurePosixPath(name).parts or path.resolve() != path or not path.is_file():
                    raise ValueError("Missing or unsafe input: " + name)
                data = path.read_bytes()
                if any(b"/" + prefix in data for prefix in (b"Users/", b"private/var/folders/")):
                    raise ValueError("Local path found in " + name)
                entry = ZipInfo(label + "/" + name)
                entry.create_system = 3
                entry.external_attr = (0o100755 if name == "test.sh" else 0o100644) << 16
                archive.writestr(entry, data, compress_type=ZIP_DEFLATED)
        with ZipFile(result) as archive:
            if archive.testzip() is not None:
                raise ValueError("Failed ZIP check")
        os.replace(result, target)
    print(target)


if __name__ == "__main__":
    export()
