# Telegrive for Windows — how the `.exe` gets built

The upstream repository already ships a Windows target (`windows/`,
`tool/build_windows.ps1`, `windows/installer/telegrive.iss`). Nothing was
rewritten: the job is build → package → hand over.

This machine cannot do it. `flutter build windows` needs Visual Studio 2022 with
the **Desktop development with C++** workload and the Windows SDK, and those are
administrator installs on this domain-joined box. So the build runs on GitHub's
Windows runner instead, from `.github/workflows/windows-build.yml`.

---

## 1. What comes out

| Artifact | What it is |
| --- | --- |
| `telegrive-1.2.2-windows-x64-setup.exe` | Installer for the person using it |
| `telegrive-1.2.2-windows-x64.zip` | The app's folder, to unpack anywhere |
| `SHA256SUMS-windows-x64.txt` | Checksums for both |

Both carry `Telegrive.exe`, `flutter_windows.dll`, `data\app.so`, `libmpv*.dll`
and the TDLib built for Windows, `tdjson.dll`. `tool/build_windows.ps1` refuses
to package a build missing any of them.

## 2. Build it

1. Create a **private** repository of your own and push this tree to it. Private
   matters: the credentials are compiled into the binary, so the artifact
   contains your `api_hash`.
2. Settings → Secrets and variables → Actions → add `TELEGRAM_API_ID` and
   `TELEGRAM_API_HASH` (same pair as the Linux workflow). The shorter names
   `API_ID` and `API_HASH` are accepted as aliases.
3. Actions → **Windows build** → *Run workflow*.
4. First run compiles TDLib from source (~20–40 min); it is cached on the TDLib
   commit plus OpenSSL version, so later runs skip it and take ~10 minutes.
5. The run also launches the built exe on the runner and uploads
   `telegrive-windows-smoke` with a log and screenshot. Check that its result is
   `PASS` before trusting the build.
6. Download `telegrive-windows-x64` from the run summary.

## 3. Install and run

- The installer is **per-user**: `%LOCALAPPDATA%\Programs\Telegrive`, no
  administrator prompt, no UAC. It closes a running Telegrive and starts the new
  one afterwards. Uninstalling leaves the drive index and settings in the app's
  data folder, so a reinstall finds them.
- The `.zip` needs nothing installed: unpack and run `Telegrive.exe`.
- The build is **unsigned**, so SmartScreen shows *"Windows protected your PC"*.
  More info → Run anyway. If the `.zip` was downloaded and unpacked, right-click
  → Properties → Unblock before running.
- If it complains about `VCRUNTIME140.dll`, install the Microsoft Visual C++
  2015–2022 x64 redistributable — Flutter links the app against the shared C
  runtime.
- Verify a download with:

  ```powershell
  Get-FileHash .\telegrive-1.2.2-windows-x64-setup.exe -Algorithm SHA256
  Get-Content .\SHA256SUMS-windows-x64.txt
  ```

## 4. What is untested

The workflow was written and checked here — YAML parsed, `actionlint` clean, the
PowerShell bodies syntax-checked and the credential step executed against sample
values — but **the build itself has never run**, because this machine has no
Visual Studio, no Windows SDK and no Flutter. `tool/build_windows.ps1` and
`tool/build_tdlib_windows.ps1` are upstream code, unmodified. The first CI run is
the real test; if a step fails it fails with the tool's own message.
