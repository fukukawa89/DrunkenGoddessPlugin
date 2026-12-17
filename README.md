# Femme Soule's Sobering Tea 

**English** | [简体中文](./README.zh-CN.md) | [日本語](./README.ja.md)

An in-game overlay control panel for ***PUKEY GODDESS SHOT TRICK*** (Unreal Engine 5.8).

**Core philosophy:** Skip repetitive roguelite grinding and RNG frustration while keeping all of Femme Soule's animations, interactions, and all 11 story endings completely intact.

![In-Game Overlay Preview](./images/1.png)

## Features

1. **Glass Reveal (Native 3D Reveal + Live Panel Sync)**
   - Invokes the native `ABCS_Glass:OpenToPlayer` function and keeps glasses revealed even after `Shuffle` and `CloseFromPlayer`, displaying the real proof directly on all 3 glasses on the table.
   - Syncs Left / Center / Right glass details to the overlay in real time: actual drink name, base proof, blessing/card multipliers, and final effective proof.
2. **Precision Alcohol Control (Player & Femme Soule)**
   - **Player side**: Lock Sober (`0` alcohol), reset to zero, `±5`, custom value, **1 Away to Bust** (preserves the full defeat animation so you can quickly enter the restroom to farm Cursed Souls), and Instant Bust.
   - **Femme Soule side**: Reset to zero, `±5`, custom value, **1 Away (Keep Scene)** (preserves the full normal victory animation), and **Overkill (+12)** (pushes past the Overkill threshold to guarantee Overkill victory & room events).
3. **Meta Progression & Save Controls**
   - Adjust Player Level (including one-click Max Lv.20 + Refill LP), Coins, Candles LP (including setting LP to `0` to trigger the *Perdition* ending), Max Alcohol Tolerance, and trigger an immediate game save.
4. **"99 Showdowns in Hell" Round Jump**
   - Unlock the 99-Duel Challenge Mode entry directly, jump straight to **Round 98** (win the final 99th match yourself to experience the hidden ending *"A Toast to Hell"* in full), jump to any custom round, or tweak Normal Mode chapter wins.
5. **Drink Deck & Trick Card Controls**
   - **Free & Unlimited Drink Reroll** (`0` cost rerolls).
   - Unlock all 12 drinks in one click and shuffle any specific drink into the current deck.
   - Upgrade all Trick Cards to `Lv.MAX`, clear seals & face-down states, and add any Trick Card directly to your hand (ignoring the hand limit, with quick buttons for **Pukey Kiss / Demon's Blessing / Double Shot / Cool Off**).
6. **Hidden Story Progress Tracker**
   - Live tracker for all 11 endings with unlock hints.
   - Inspect and safely tweak hidden story flags: Femme's room visits (`OneNightCount`), the 3 paintings inspection progress, key items (Silver Key / Gold Key / Goddess Fragment), collected souls list, Black Rabbit Memo, Ice Pick overuse alert, and one-click exploration soul refresh.
7. **Full 15-Language Localization (Aligned with Official Game Languages)**
   - Supports all **15 official languages**: English, `日本語`, `简体中文`, `繁體中文`, `한국어`, `Русский`, `Français`, `Deutsch`, `Español (España)`, `Español (Latinoamérica)`, `Italiano`, `Português (Brasil)`, `Polski`, `Türkçe`, `ไทย`.
   - **Auto-follows in-game language by default**: Reads the live UE5 active culture (`UKismetInternationalizationLibrary` / `BCS_UserSettingsSubsystem`) and automatically updates the overlay UI, status messages, and drink/card/key-item names whenever you switch languages in-game.
   - **Manual override & custom locales**: Switch languages manually from the title bar dropdown with persistent preference saving, or drop custom translation files into `panel/locales/<culture>.json`.

## Hotkeys

| Hotkey | Action |
|---|---|
| `F1` / `Insert` | Show / hide the overlay control panel anytime in-game |
| `F2` | Toggle **Glass Reveal** |
| `F3` | Toggle **Lock Player Sober (`0` alcohol)** |
| `F4` | Push Femme Soule to **Overkill (`Max + 12`)** |
| `F5` | Set Player to **1 Away to Bust** (quick defeat into restroom) |
| `F6` | Toggle **Free Unlimited Drink Reroll** |

## Requirements

- Windows 10 / 11 (64-bit)
- *PUKEY GODDESS SHOT TRICK* (Steam version)
- [UE4SS v4.0.0+](https://github.com/UE4SS-RE/RE-UE4SS/releases) (Experimental / Release build supporting UE 5.8)
- [.NET 9 SDK](https://dotnet.microsoft.com/download/dotnet/9.0) (required when building the overlay from source; only .NET 9 Desktop Runtime is needed when using prebuilt binaries)

## Installation & Usage

1. **Install or prepare UE4SS**: Download a UE 5.8-compatible `UE4SS` archive from [RE-UE4SS Releases](https://github.com/UE4SS-RE/RE-UE4SS/releases), then do either of the following:
   - Extract it directly into `<GameDir>\PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64\`; or
   - Place the `.zip` archive in this repository's `deps\` folder so the install script extracts it automatically.
2. **Run the install script** (auto-detects your Steam game directory, compiles the overlay, and deploys the plugin):
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\install.ps1
   ```
   To specify the game path or UE4SS archive manually:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\install.ps1 `
     -GameDir "C:\Program Files (x86)\Steam\steamapps\common\PUKEY_GODDESS_SHOT_TRICK" `
     -Ue4ssZip ".\deps\UE4SS_v4.0.0.zip"
   ```
3. **Launch the game**: Start *PUKEY GODDESS SHOT TRICK* directly from Steam. The plugin and overlay panel will load automatically, and the panel closes automatically when you exit the game.

## Uninstall & Temporary Disable

- Uninstall the plugin only (keeps UE4SS):
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\scripts\uninstall.ps1
  ```
- Uninstall both the plugin and UE4SS completely:
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\scripts\uninstall.ps1 -RemoveUE4SS
  ```
- To temporarily disable UE4SS without uninstalling, add `--disable-ue4ss` to the game's Steam Launch Options.

## Project Structure

```text
├── images/                         # README screenshots
├── mods/DrunkenGoddessHelper/
│   └── Scripts/
│       ├── main.lua                # UE4SS in-game hooks, hotkeys & IPC bridge
│       └── json.lua                # UTF-8 safe Lua JSON encoder/decoder
├── overlay/DrunkenGoddessPanel/    # .NET 9 WPF dark-bar multilingual overlay
│   └── Locales/                    # 15-language localization dictionaries
└── scripts/
    ├── install.ps1                 # Build & deployment script
    └── uninstall.ps1               # Uninstall script
```

## Disclaimer

- This project is intended solely for single-player personal study and leisure. It **does not include any game files, game art/audio assets, or third-party UE4SS binaries**. Please support the official game.
- Please back up your save files before modifying story or progression data.

## License

Licensed under the [MIT License](./LICENSE).
