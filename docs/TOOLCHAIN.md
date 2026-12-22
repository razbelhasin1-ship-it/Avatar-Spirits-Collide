# Pinned toolchain

| Tool | Version | SHA-256 |
|---|---|---|
| Godot editor, Linux x86_64 | 4.8-stable (`4.8.stable.official.6b1d9928d`) | `df6cc1aa1dab73ae61bfe9607a4cbcd8e9d8312f1c2792bc7234c2c3bb3b8893` |
| Godot export templates | 4.8.stable | `b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78` |
| Blender Python module (`bpy`) | 5.3.1 | from PyPI |

Both Godot files come from the `4.8-stable` release of godotengine/godot on GitHub.
The editor and the templates must always be the same version.

The template APK reports minimum Android SDK 24 (Android 7.0) and target SDK 36.

## Commands

Combat tests:

    godot --headless --path game -s res://tests/run_sim_tests.gd

Rebuild fighter models:

    python art/build_fighters.py game/assets/fighters

Render model turnarounds:

    godot --path game -s res://tests/preview_fighters.gd -- OUT_DIR juno corin
