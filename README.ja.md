# ファム・スールの酔い覚まし茶

[English](./README.md) | [简体中文](./README.zh-CN.md) | **日本語**

『***PUKEY GODDESS SHOT TRICK***』（Unreal Engine 5.8）向けのゲーム内 **UE4SS v4.0.0** プラグイン＋ダークバー風マルチリンガル・オーバーレイパネル。

基本コンセプト：**繰り返しのローグライト周回や運ゲーのストレスを省きつつ、ファム・スールの演出アニメーション・掛け合い・全 11 種のマルチエンディング体験をそのまま楽しめます。**

![ゲーム内オーバーレイ動作スクリーンショット](./images/1.png)

## 主な機能

1. **グラス透視（ネイティブ 3D 公開＋パネルリアルタイム同期）**
   - ゲームネイティブの `ABCS_Glass:OpenToPlayer` を呼び出し、シャッフル（`Shuffle`）や裏返し（`CloseFromPlayer`）後もテーブル上の 3 つのグラスの実際の度数を公開し続けます。
   - 左／中央／右グラスのドリンク名、基本度数、祝福・カード倍率、最終有効度数をオーバーレイにリアルタイム同期します。
2. **プレイヤー＆ファム・スール酩酊度の精密コントロール**
   - **プレイヤー側**：酩酊 0 固定、0 にリセット、±5、任意値指定、**あと 1 で嘔吐（敗北演出を保持したまま素早くトイレへ行き呪われた魂を回収可能）**、即時嘔吐。
   - **ファム・スール側**：0 にリセット、±5、任意値指定、**あと 1 で嘔吐（通常勝利演出を保持）**、**ワンクリック超酔いライン（上限 +12、オーバーキル勝利＆女神の部屋イベント確定）**。
3. **局外育成＆セーブ操作**
   - プレイヤーレベル（ワンクリックで Lv.20 最大＋ロウソク LP 全回復）、所持コイン、ロウソク LP（`0` に設定して「永劫沈淪」エンドを回収可能）、酒量上限の調整および即時セーブに対応。
4. **「地獄の 99 連戦」ラウンドジャンプ**
   - 99 連戦チャレンジモードを直接解放し、**第 98 戦へワンクリック移動**可能（最終 99 戦目を自力で勝利して隠しエンディング「地獄に乾杯」をフル演出で視聴できます）。任意ラウンド指定や通常ストーリーの勝利数微調整にも対応。
5. **ドリンク＆トリックカード操作**
   - **ドリンク変更の無料＆無制限化**（リロール消費 0）。
   - 全 12 種のドリンクを一括解放、指定ドリンクを現在デッキへシャッフル追加。
   - 全トリックカードを `Lv.MAX` へ一括強化、封印・裏向き状態の解除、手札上限を無視した任意カード配布（**嘔吐のキス／悪魔の祝福／ダブルショット／クールダウン（氷錐）**のクイックボタン付き）。
6. **隠しストーリー進行トラッカー**
   - 全 11 種エンディングの達成状況と解放ヒントをリアルタイム表示。
   - 隠しフラグの確認と安全な微調整：女神の部屋訪問回数（`OneNightCount`）、3 枚の絵画調査進捗、キーアイテム（白銀の鍵／黄金の鍵／女神の欠片）、獲得済み魂リスト、黒ウサギメモ、氷錐使用警告、探索エリアの魂再配置。
7. **15 言語フルローカライズ（ゲーム公式言語に完全準拠）**
   - ゲーム本体と同一の **15 言語** に対応：English、`日本語`、`简体中文`、`繁體中文`、`한국어`、`Русский`、`Français`、`Deutsch`、`Español (España)`、`Español (Latinoamérica)`、`Italiano`、`Português (Brasil)`、`Polski`、`Türkçe`、`ไทย`。
   - **デフォルトでゲーム内言語に自動連動**：Lua 側で UE5 の現在言語（`UKismetInternationalizationLibrary` / `BCS_UserSettingsSubsystem`）をリアルタイム取得し、ゲーム内で言語を切り替えるとパネル UI・ステータスメッセージ・ドリンク／カード／アイテム名も自動同期されます。
   - **手動切替＆カスタム辞書対応**：タイトルバーのドロップダウンからいつでも手動切替（設定保存）が可能。`panel/locales/<culture>.json` にカスタム翻訳ファイルを配置して上書きすることもできます。

## ホットキー一覧

| ホットキー | 機能 |
|---|---|
| `F1` / `Insert` | オーバーレイパネルの表示／非表示切替 |
| `F2` | 「グラス透視」の ON / OFF |
| `F3` | 「プレイヤー酩酊 0 固定」の ON / OFF |
| `F4` | ファム・スールを「超酔いライン（上限 +12）」へ設定 |
| `F5` | プレイヤーを「あと 1 で嘔吐（トイレ行き速敗）」へ設定 |
| `F6` | 「ドリンク無料無制限リロール」の ON / OFF |

## 動作環境

- Windows 10 / 11（64-bit）
- 『PUKEY GODDESS SHOT TRICK』（Steam 版）
- [UE4SS v4.0.0+](https://github.com/UE4SS-RE/RE-UE4SS/releases)（UE 5.8 対応の Experimental / Release 版）
- [.NET 9 SDK](https://dotnet.microsoft.com/download/dotnet/9.0)（ソースからビルドする場合に必要。ビルド済みバイナリを利用する場合は .NET 9 Desktop Runtime のみで動作します）

## インストールと使い方

1. **UE4SS を準備**：[RE-UE4SS Releases](https://github.com/UE4SS-RE/RE-UE4SS/releases) から UE 5.8 対応の `UE4SS` アーカイブを入手し、いずれかを行ってください：
   - ゲームフォルダ内の `PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64\` へ直接展開する；または
   - 本リポジトリの `deps\` フォルダに `.zip` を配置する（インストールスクリプトが自動展開します）。
2. **インストールスクリプトを実行**（Steam のゲームフォルダを自動検出し、パネルのビルドとプラグイン配置を実行します）：
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\install.ps1
   ```
   ゲームパスや UE4SS 圧縮ファイルを明示指定する場合：
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\install.ps1 `
     -GameDir "C:\Program Files (x86)\Steam\steamapps\common\PUKEY_GODDESS_SHOT_TRICK" `
     -Ue4ssZip ".\deps\UE4SS_v4.0.0.zip"
   ```
3. **ゲームを起動**：そのまま Steam から『PUKEY GODDESS SHOT TRICK』を起動するとプラグインとオーバーレイパネルが自動起動します。ゲーム終了時にパネルも自動終了します。

## アンインストール・一時無効化

- 本プラグインのみアンインストール（UE4SS は残す）：
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\scripts\uninstall.ps1
  ```
- UE4SS ごと完全にアンインストール：
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\scripts\uninstall.ps1 -RemoveUE4SS
  ```
- アンインストールせずに一時無効化したい場合は、Steam の起動オプションに `--disable-ue4ss` を追加してください。

## プロジェクト構成

```text
├── images/                         # README 用スクリーンショット
├── mods/DrunkenGoddessHelper/
│   └── Scripts/
│       ├── main.lua                # UE4SS ゲーム内フック・ホットキー・IPC 通信
│       └── json.lua                # Lua JSON エンコーダー／デコーダー
├── overlay/DrunkenGoddessPanel/    # .NET 9 WPF ダークバー風マルチリンガルパネル
│   └── Locales/                    # 15 言語ローカライズ辞書
└── scripts/
    ├── install.ps1                 # ビルド＆配置スクリプト
    └── uninstall.ps1               # アンインストールスクリプト
```

## 免責事項

- 本プロジェクトはシングルプレイでの個人学習・カジュアル体験を目的としており、**ゲーム本体ファイル、ゲーム内アート／音声アセット、サードパーティ製 UE4SS バイナリは一切含みません**。ぜひ正規版ゲームを応援してください。
- 進行状況・セーブデータに関わる機能を使用する前に、あらかじめセーブデータのバックアップを推奨します。

## ライセンス

[MIT License](./LICENSE) の下で公開されています。
