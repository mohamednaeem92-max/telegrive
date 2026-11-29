# Telegrive on Linux Mint 22.x — Build Runbook

Decisions locked: **native build on Mint 22.x (x64)**, ship **`.deb` + AppImage**,
**keep the Telegrive identity**, **personal build only** (no CI, no APT repo, no
rebrand, no Flatpak). Telegram `api_id`/`api_hash` already in hand.

Repo: `github.com/daveragos/telegrive` @ `v1.2.2` (app `1.2.2+5`, GPLv3).

---

## 0. Why this is a build, not a port

Telegrive is Flutter. The same Dart UI compiles to a GTK 3 + Skia binary. The repo
already contains the whole Linux target — CMake runner, TDLib build script, AppImage
packaging, desktop sidebar, tray, autostart, systemd sleep inhibitor, `gio mount`
drive. `TECHNICAL.md` calls it *"built by `tool/build_linux.sh`, not released yet."*

What was missing, and is now addressed:

| Gap | Status |
| --- | --- |
| No TDLib binary (`linux/tdlib/` git-ignored) | `tool/build_tdlib_linux.sh` (exists) |
| No Telegram credentials → **clone does not compile** | Steps 1–2 below |
| No `.deb` | `tool/build_deb_linux.sh` (**added**) |
| No CI / repo | Out of scope by decision |

---

## 1. Machine setup (once)

```bash
sudo apt update
sudo apt install -y docker.io git curl

# Let docker run without sudo, then log out and back in.
sudo usermod -aG docker "$USER"
newgrp docker

docker run --rm hello-world     # must succeed
```

Runtime libraries (also pulled in by the `.deb`; needed now to run the AppImage):

```bash
sudo apt install -y libgtk-3-0t64 libsecret-1-0 \
                    libayatana-appindicator3-1 libmpv2 libfuse2t64
```

`libfuse2t64` is **required on Mint 22** — without it an AppImage refuses to start.

You do **not** need Flutter on the host: `build_linux.sh` clones Flutter 3.47.4
inside the container.

---

## 2. Clone and give it credentials

```bash
git clone https://github.com/daveragos/telegrive.git
cd telegrive

# The build cannot compile without this file: AppConfig references it as the
# default for its --dart-define values.
cat > lib/core/config/telegram_api.dart <<'EOF'
// ignore_for_file: file_names
abstract final class TelegramApi {
  static const int apiId = YOUR_API_ID;
  static const String apiHash = 'YOUR_API_HASH';
}
EOF

# The same pair for release-style builds.
cat > telegram_api.json <<'EOF'
{"TELEGRAM_API_ID":"YOUR_API_ID","TELEGRAM_API_HASH":"YOUR_API_HASH"}
EOF
```

Both files are git-ignored, so they stay local. Substitute the real values from
<https://my.telegram.org> → API development tools.

---

## 3. Build TDLib (~1–3 h, unattended)

```bash
tool/build_tdlib_linux.sh x64
```

- Runs inside `ubuntu:22.04`, so the library needs nothing newer than glibc 2.35
  (Mint 21.x and 22.x both qualify).
- Builds TDLib 1.8.36 (commit `87d8810…`) with OpenSSL 3.5.9 and the C++ runtime
  linked in statically.
- Parallelism is `RAM/2` jobs because some TDLib translation units need ~2 GB each.
  Override with `TDLIB_JOBS=2` on a small machine.
- Writes `linux/tdlib/linux-x64/libtdjson.so`, which git ignores.

---

## 4. Build the app (~10–20 min)

```bash
tool/build_linux.sh x64 --dart-define-from-file=telegram_api.json
```

Output in `build/linux-release/`:

```
telegrive-1.2.2-linux-x64.tar.gz        the folder, relocatable
Telegrive-1.2.2-x86_64.AppImage         one self-contained file
SHA256SUMS-linux-x64.txt
```

First run:

```bash
chmod +x build/linux-release/Telegrive-1.2.2-x86_64.AppImage
./build/linux-release/Telegrive-1.2.2-x86_64.AppImage
```

If it fails on FUSE, either install `libfuse2t64` (step 1) or run
`./Telegrive-*.AppImage --appimage-extract-and-run`.

---

## 5. Smoke test

Run through this before packaging — every item is a real failure mode on Cinnamon.

- [ ] Sign in with phone + code
- [ ] Sign in by scanning a QR from Telegram on another device
- [ ] Drive channel is created and visible in the Telegram app
- [ ] Upload 10 MB, 500 MB, and a file over 2 GB; download each back byte-identical
- [ ] Play an MKV/HEVC video and a music file; open a PDF — all without downloading first
- [ ] Drop a file into a watched folder; it uploads within a minute
- [ ] Tray icon appears; closing the window hides to tray; clicking restores
- [ ] Autostart at login starts hidden
- [ ] System does not suspend mid-transfer (systemd inhibitor)
- [ ] Drive appears in Nemo via gio/WebDAV
- [ ] Pull the network: uploads queue; reconnect drains them
- [ ] Light and dark theme; 100 %, 125 %, 200 % scaling
- [ ] `Settings › Check my drive` reports clean
- [ ] Keyring prompt appears once on first launch, then never again

---

## 6. Package as `.deb`

```bash
tool/build_deb_linux.sh x64
```

Produces `build/linux-release/telegrive_1.2.2_amd64.deb` (~150–200 MB, xz).

Layout:

```
/opt/telegrive/                          telegrive, lib/, data/
/usr/bin/telegrive                       → /opt/telegrive/telegrive
/usr/share/applications/dev.ragoose.telegrive.desktop
/usr/share/icons/hicolor/512x512/apps/dev.ragoose.telegrive.png
/usr/share/doc/telegrive/copyright
```

Dependencies are declared, not bundled:

```
libgtk-3-0t64 | libgtk-3-0, libsecret-1-0,
libayatana-appindicator3-1, libmpv2 | libmpv1
```

The `t64` alternatives matter: Ubuntu 24.04 (Mint 22) renamed GTK 3 to
`libgtk-3-0t64`, and mpv is `libmpv2` there but `libmpv1` on Mint 21.

Install and remove:

```bash
sudo apt install ./build/linux-release/telegrive_1.2.2_amd64.deb
sudo apt remove telegrive
```

`apt` (not `dpkg -i`) so the dependencies resolve in one step.

---

## 7. Known behaviour on Linux

| Topic | Behaviour |
| --- | --- |
| App lock | **Off.** `AppPlatform.canLock` is `false` on Linux; no fingerprint/PIN lock. |
| Share out to other apps | **Off.** `canShareFiles` is `false` on Linux. |
| Photo library backup | Not applicable; desktop uses **watched folder sync** instead. |
| Google Photos import, camera scanner | Android only. |
| Window chrome | Traditional title bar on Cinnamon (the runner drops the GTK header bar when the WM is not GNOME Shell) — intended. |
| Data location | Config/DB under `~/.local/share/`, cache under `~/.cache/`, downloads under `~/Downloads/Telegrive`. `apt remove` does not touch these. |

---

## 8. Troubleshooting

| Symptom | Cause / fix |
| --- | --- |
| AppImage won't start, "dlopen(): error loading libfuse.so.2" | `sudo apt install libfuse2t64` |
| Build fails: `libtdjson.so is missing` | Run step 3 first |
| Build fails: `telegram_api.dart` not found | Step 2 |
| TDLib build killed (OOM) | `TDLIB_JOBS=2 tool/build_tdlib_linux.sh x64` |
| No tray icon | Check the XApp Status Applet is on the panel; confirm `libayatana-appindicator3-1` is installed |
| Keyring prompt every launch | Unlock the Login keyring; confirm `gnome-keyring` is installed |
| Video won't play | Confirm `libmpv2`; check `mpv --version` |
| `apt install ./…deb` complains about `libgtk-3-0t64` | On Mint 21 install the plain `libgtk-3-0` first; the alternative covers it |

---

## 9. Effort

| Step | Time |
| --- | --- |
| 1–2 setup + credentials | 30 min |
| 3 TDLib | 1–3 h unattended |
| 4 app build + first run | 30 min |
| 5 smoke test + fixes | 0.5–2 days |
| 6 `.deb` + clean-VM install | 2–4 h |

Realistically: **a working app on your desktop in one evening**, a
smoke-tested `.deb` in **2–3 days**.

---

## 10. Building from this Windows machine

The Windows box inspected here **cannot** build the app:

| Check | Result | Consequence |
| --- | --- | --- |
| Local administrator | No (`Asaid`, `IS`, `IT-Service Desk Group`, `Itd` are) | Cannot enable WSL2 or install Docker |
| Domain | `ALAMEDA-HC`, domain-joined | Managed workstation; policy applies |
| WSL2 | Not installed, `vmcompute.exe` absent | Needs admin + reboot |
| RAM | 7.7 GB | TDLib needs ~2 GB per compile unit; host would swap |
| Disk / CPU | 282 GB free, 28 cores | Fine |
| Hypervisor | Present (VBS) | WSL2 would work *if* enabled |

Flutter cannot cross-compile to Linux from Windows: it needs clang and the GTK
development headers. So "build here" means "run a Linux toolchain here", which
requires a driver install and admin rights.

### Route A — build on GitHub's runner (works from this machine, no admin)

`.github/workflows/linux-build.yml` (added) does the whole thing on
`ubuntu-22.04` — 16 GB RAM, 4 cores — and leaves the `.deb`, AppImage and
`tar.gz` as downloadable artifacts.

1. Fork `daveragos/telegrive` to your own GitHub account (**keep it private**:
   the artifact embeds your `api_hash`).
2. Copy `tool/build_deb_linux.sh` and `.github/workflows/linux-build.yml` into
   the fork and commit.
3. Add repository secrets `TELEGRAM_API_ID` and `TELEGRAM_API_HASH`
   (Settings → Secrets and variables → Actions). `API_ID` and `API_HASH` are
   accepted as aliases.
4. Actions → *Linux build* → **Run workflow**.
5. First run: TDLib compiles (~40–70 min) and is cached by TDLib/OpenSSL
   commit. Later runs are ~10 minutes.
6. Download `telegrive-linux-x64` from the run summary.

This is the only route that builds the app *without* a Linux machine in front of
you, and its 16 GB runner is the reason it succeeds where 7.7 GB would not.

The same route builds the Windows `.exe`: `.github/workflows/windows-build.yml`
runs `tool/build_windows.ps1` on `windows-2022`, which has Visual Studio 2022 with
the C++ workload that this machine cannot install. See `WINDOWS_BUILD.md`.

### Route B — the Mint machine (the original answer)

Unchanged: run sections 1–6 on Mint. Fastest overall, no policy friction,
~1 evening.

### Route C — ask IT for WSL2

Would still leave 7.7 GB of RAM for a compile that wants 2 GB per job. Expect a
denial and a slow build even if approved.

### Route D — portable QEMU in user space

No admin needed, but pure emulation: the TDLib build alone becomes 10–40 hours.
Not viable.

---

## 11. Note on what is untested

`tool/build_deb_linux.sh` was written and reviewed here, but this machine has no
bash, no Docker and no WSL, so it has **not been executed**. Its first run on Mint
is the test; if `dpkg-deb` objects, the error will name the field. The rest of the
pipeline (`build_tdlib_linux.sh`, `build_linux.sh`) is upstream code, unmodified.
