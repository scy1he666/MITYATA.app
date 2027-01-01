"""Pack the Windows build and editable project into a single portable ZIP."""

from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "export"
BUILD = OUT / "Windows"
ARCHIVE = OUT / "MITYATA-Winter-Windows-x64.zip"
PROJECT_FILES = ("project.godot", "export_presets.cfg", "README.md", "MITYATA.command", ".gitignore")
FOLDERS = ("WinterDriftMap", "tools", "assets", "scenes", "resources", "scripts", "tests", "docs")
SOURCE = OUT / "MITYATA-Winter-source.zip"
SUFFIXES = {".hdr", ".wav", ".m4a", ".glb", ".jpg", ".jpeg", ".webp", ".svg", ".import", ".gdshader", ".tscn", ".tres", ".gd", ".md", ".png", ".txt", ".sh", ".py"}


def project_files():
    for filename in PROJECT_FILES:
        yield ROOT / filename
    for folder in FOLDERS:
        for path in sorted((ROOT / folder).rglob("*")):
            if path.is_symlink() or not path.is_file() or path.name.startswith("._"):
                continue
            # Default GLB import settings. A fresh editor creates a new cache path.
            if path.name == "lada_2107.glb.import":
                continue
            if path.suffix in SUFFIXES or path.name == ".gdignore":
                yield path


def main():
    readme = (ROOT / "docs/START-WINDOWS.txt").read_text(encoding="utf-8")
    (BUILD / "START.txt").write_bytes(readme.replace("\n", "\r\n").encode("utf-8-sig"))
    tmp = ARCHIVE.with_suffix(".zip.tmp")
    with ZipFile(tmp, "w", ZIP_DEFLATED, compresslevel=6) as archive:
        for filename in ("START.txt", "MITYATA.exe", "MITYATA.pck", "Notices.txt"):
            if not (BUILD / filename).stat().st_size:
                raise ValueError(f"Empty build file: {filename}")
            archive.write(BUILD / filename, "MITYATA/" + filename)
        for path in project_files():
            archive.write(path, "MITYATA/Project/" + path.relative_to(ROOT).as_posix())
    with ZipFile(tmp) as archive:
        bad_member = archive.testzip()
        if bad_member:
            raise ValueError(f"Corrupt ZIP member: {bad_member}")
    tmp.replace(ARCHIVE)
    print(f"{ARCHIVE.name}  {ARCHIVE.stat().st_size:,} bytes")
    tmp = SOURCE.with_suffix(".zip.tmp")
    with ZipFile(tmp, "w", ZIP_DEFLATED, compresslevel=6) as archive:
        for path in project_files():
            archive.write(path, "MITYATA/" + path.relative_to(ROOT).as_posix())
    with ZipFile(tmp) as archive:
        if archive.testzip():
            raise ValueError("Source ZIP is corrupt")
    tmp.replace(SOURCE)
    print(f"{SOURCE.name}  {SOURCE.stat().st_size:,} bytes")
    winter = OUT / "WinterDriftMap.zip"
    tmp = winter.with_suffix(".zip.tmp")
    with ZipFile(tmp, "w", ZIP_DEFLATED, compresslevel=6) as archive:
        for path in project_files():
            relative = path.relative_to(ROOT)
            if relative.parts[0] == "WinterDriftMap":
                archive.write(path, relative.as_posix())
    with ZipFile(tmp) as archive:
        if archive.testzip() or "WinterDriftMap/WinterDriftMap.tscn" not in archive.namelist():
            raise ValueError("Invalid map ZIP")
    tmp.replace(winter)
    print(f"{winter.name}  {winter.stat().st_size:,} bytes")


if __name__ == "__main__":
    main()
