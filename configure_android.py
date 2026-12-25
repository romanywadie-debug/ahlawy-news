# -*- coding: utf-8 -*-
"""
Configures freshly generated Android platform files in CI:
  1. Sets Arabic launcher label "أهلاوي" and required Photo/Video Gallery permissions.
  2. Generates all mipmap launcher icon sizes from assets/app_icon.png.
  3. Detects exact androidx.media3 version used by video_player_android (prevents version clash),
     ensures minSdk >= 21, and adds media3-transformer + media3-effect + media3-common.
  4. Installs native_android/MainActivity.kt with the exact generated Android package name.
"""

from pathlib import Path
import os
import re
from PIL import Image

APP_LABEL = "أهلاوي"
MANIFEST_PATH = Path("android/app/src/main/AndroidManifest.xml")
RES_DIR = Path("android/app/src/main/res")
ICON_SRC = Path("assets/app_icon.png")
NATIVE_MAIN_ACTIVITY = Path("native_android/MainActivity.kt")

PERMISSIONS_BLOCK = """    <uses-permission android:name="android.permission.READ_MEDIA_IMAGES"/>
    <uses-permission android:name="android.permission.READ_MEDIA_VIDEO"/>
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29"/>
"""


def detect_media3_version(fallback: str = "1.5.1") -> str:
    """Match exact androidx.media3 version from installed video_player_android plugin."""
    pub_cache = Path(os.environ.get("PUB_CACHE", Path.home() / ".pub-cache"))
    hosted = pub_cache / "hosted" / "pub.dev"
    if hosted.exists():
        candidates = sorted(hosted.glob("video_player_android-*"), reverse=True)
        for pkg_dir in candidates:
            for gname in ("android/build.gradle", "android/build.gradle.kts"):
                gfile = pkg_dir / gname
                if not gfile.exists():
                    continue
                txt = gfile.read_text(encoding="utf-8", errors="ignore")
                m = re.search(r"media3_version\s*=\s*['\"]([0-9.]+)['\"]", txt)
                if m:
                    print(f"Detected Media3 version {m.group(1)} from {gfile}")
                    return m.group(1)
                m2 = re.search(r"androidx\.media3:media3-[a-z-]+:([0-9.]+)", txt)
                if m2:
                    print(f"Detected Media3 version {m2.group(1)} from {gfile}")
                    return m2.group(1)
    print(f"Using fallback Media3 version {fallback}")
    return fallback


def patch_manifest() -> None:
    if not MANIFEST_PATH.exists():
        raise FileNotFoundError(f"Missing {MANIFEST_PATH}")
    text = MANIFEST_PATH.read_text(encoding="utf-8")
    text = re.sub(r'android:label="[^"]*"', f'android:label="{APP_LABEL}"', text, count=1)
    if "READ_MEDIA_VIDEO" not in text:
        text = text.replace("<application", PERMISSIONS_BLOCK + "    <application", 1)
    MANIFEST_PATH.write_text(text, encoding="utf-8")
    print("Patched AndroidManifest.xml with Arabic label and photo/video permissions.")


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


def patch_gradle_and_media3(media3_ver: str) -> None:
    kts_path = Path("android/app/build.gradle.kts")
    groovy_path = Path("android/app/build.gradle")

    if kts_path.exists():
        content = kts_path.read_text(encoding="utf-8")
        content = re.sub(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 21", content)
        if "media3-transformer" not in content:
            content += f"""

dependencies {{
    implementation("androidx.media3:media3-transformer:{media3_ver}")
    implementation("androidx.media3:media3-effect:{media3_ver}")
    implementation("androidx.media3:media3-common:{media3_ver}")
}}
"""
        kts_path.write_text(content, encoding="utf-8")
        print(f"Patched {kts_path} with minSdk=21 and Media3 {media3_ver}")
    elif groovy_path.exists():
        content = groovy_path.read_text(encoding="utf-8")
        content = re.sub(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 21", content)
        if "media3-transformer" not in content:
            content += f"""

dependencies {{
    implementation "androidx.media3:media3-transformer:{media3_ver}"
    implementation "androidx.media3:media3-effect:{media3_ver}"
    implementation "androidx.media3:media3-common:{media3_ver}"
}}
"""
        groovy_path.write_text(content, encoding="utf-8")
        print(f"Patched {groovy_path} with minSdk=21 and Media3 {media3_ver}")


def install_main_activity() -> None:
    if not NATIVE_MAIN_ACTIVITY.exists():
        raise FileNotFoundError(f"Missing {NATIVE_MAIN_ACTIVITY}")
    kotlin_root = Path("android/app/src/main/kotlin")
    targets = list(kotlin_root.rglob("MainActivity.kt"))
    if not targets:
        raise FileNotFoundError("Could not find generated MainActivity.kt under android/app/src/main/kotlin")
    target = targets[0]
    existing = target.read_text(encoding="utf-8")
    m = re.search(r"^\s*package\s+([A-Za-z0-9_.]+)", existing, re.MULTILINE)
    pkg_name = m.group(1) if m else "com.romanywadie.ahlawy_news"

    template = NATIVE_MAIN_ACTIVITY.read_text(encoding="utf-8")
    final_kt = template.replace("__PACKAGE_NAME__", pkg_name)
    target.write_text(final_kt, encoding="utf-8")
    print(f"Installed native Media3 Video Export MainActivity.kt (package {pkg_name}) at {target}")


if __name__ == "__main__":
    media3_ver = detect_media3_version()
    patch_manifest()
    generate_mipmap_icons()
    patch_gradle_and_media3(media3_ver)
    install_main_activity()
