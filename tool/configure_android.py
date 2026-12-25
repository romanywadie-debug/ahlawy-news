# -*- coding: utf-8 -*-
"""
Configures freshly generated Android platform files in CI:
  1. Sets Arabic launcher label "أهلاوي" and required Gallery/Media permissions in AndroidManifest.xml.
  2. Generates all mipmap launcher icon sizes from assets/app_icon.png.
  3. Ensures minSdk >= 21 in build.gradle / build.gradle.kts.
"""

from pathlib import Path
import re
from PIL import Image

APP_LABEL = "أهلاوي"
MANIFEST_PATH = Path("android/app/src/main/AndroidManifest.xml")
RES_DIR = Path("android/app/src/main/res")
ICON_SRC = Path("assets/app_icon.png")

PERMISSIONS_BLOCK = """    <uses-permission android:name="android.permission.READ_MEDIA_IMAGES"/>
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29"/>
"""


def patch_manifest() -> None:
    if not MANIFEST_PATH.exists():
        raise FileNotFoundError(f"Missing {MANIFEST_PATH}")
    text = MANIFEST_PATH.read_text(encoding="utf-8")

    # Replace android:label="..."
    text = re.sub(r'android:label="[^"]*"', f'android:label="{APP_LABEL}"', text, count=1)

    # Inject permissions right before <application if not already present
    if "READ_MEDIA_IMAGES" not in text:
        text = text.replace("<application", PERMISSIONS_BLOCK + "    <application", 1)

    MANIFEST_PATH.write_text(text, encoding="utf-8")
    print("Patched AndroidManifest.xml with Arabic label and media permissions.")


def generate_mipmap_icons() -> None:
    if not ICON_SRC.exists():
        print("Warning: assets/app_icon.png not found, skipping icon generation.")
        return
    src = Image.open(ICON_SRC).convert("RGBA")
    densities = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    resample = getattr(Image, "Resampling", Image).LANCZOS
    for folder, px in densities.items():
        target_dir = RES_DIR / folder
        target_dir.mkdir(parents=True, exist_ok=True)
        resized = src.resize((px, px), resample)
        resized.save(target_dir / "ic_launcher.png", format="PNG")
    print("Generated mipmap launcher icons from assets/app_icon.png.")


def ensure_min_sdk() -> None:
    for gradle_path in (Path("android/app/build.gradle.kts"), Path("android/app/build.gradle")):
        if gradle_path.exists():
            content = gradle_path.read_text(encoding="utf-8")
            updated = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 21", content)
            updated = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 21", updated)
            if updated != content:
                gradle_path.write_text(updated, encoding="utf-8")
                print(f"Updated minSdk=21 in {gradle_path}")
            break


if __name__ == "__main__":
    patch_manifest()
    generate_mipmap_icons()
    ensure_min_sdk()
