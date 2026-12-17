# 梵·醺儿的醒酒茶

[English](./README.md) | **简体中文** | [日本語](./README.ja.md)

《酒鬼女神的酒诡》的悬浮控制面板。

核心理念：**跳过重复耗时的肉鸽刷刷刷与看脸折磨，同时完整保留梵·醺儿的演出动画、互动与 11 个多结局剧情体验。**

![游戏内悬浮面板运行截图](./images/1.png)

## 功能一览

1. **酒杯明牌透视（原生 3D 翻牌 + 面板同步）**
   - 直接调用游戏原生 `ABCS_Glass:OpenToPlayer` 并在洗杯（`Shuffle`）与翻面（`CloseFromPlayer`）后保持明牌，桌上 3 个酒杯直接显示真实度数。
   - 面板同步显示左/中/右杯的真实酒名、基础度数、祝福/卡牌倍率与实际生效度数。
2. **精细化双方醉酒度控制**
   - **玩家侧**：锁定不醉（0 醉酒度）、清零、±5、自定义数值、**差 1 度爆吐（保留落败动画，速进厕所刷诅咒之魂）**、立即爆吐。
   - **梵·醺儿侧**：清零、±5、自定义数值、**差 1 度必吐（保留完整胜利动画）**、**一键拉至超醉线（上限 +12，稳出超醉结算与进房事件）**。
3. **局外养成一键拉满**
   - 自由修改玩家等级（含一键满级 Lv.20 + 补满 LP）、硬币数量、蜡烛残机 LP（支持设为 `0` 以触发「永劫沉沦」结局）、酒量上限，以及一键保存存档。
4. **“地狱 99 场对决”胜场跳转**
   - 支持直接解锁 99 场挑战模式入口，并一键跳至**第 98 场**（自己正常赢下最后第 99 场，完整欣赏隐藏结局「为地狱干杯」），也可自定义跳转到任意场次或调整普通模式章节胜场。
5. **酒单与酒诡卡控制**
   - **免费且无限「更改」酒单**（重随酒单 0 消耗）。
   - 一键解锁全部 12 款酒品、指定酒品洗入本局牌库。
   - 全量酒诡卡一键升至 `Lv.MAX`、解除封印/盖牌、无视手牌上限指定发放任意酒诡卡（内置 **呕吐之吻 / 恶魔的祝福 / 双杯双饮 / 冷静(冰锥)** 快捷按钮）。
6. **隐藏剧情进度面板**
   - 实时透视 11 个结局达成情况（附触发提示）。
   - 实时显示并可安全微调隐藏状态：进入女神房间次数（`OneNightCount`）、三幅画调查进度、关键道具（白银之钥/黄金之钥/女神碎片）、已收集灵魂列表、黑兔子备忘录、冰锥自毁警戒，以及探索模式灵魂分布一键刷新。
7. **15 门语言全量本地化（与游戏官方语言完全对齐）**
   - 完整支持与游戏本体完全一致的 **15 门语言**：English、`日本語`、`简体中文`、`繁體中文`、`한국어`、`Русский`、`Français`、`Deutsch`、`Español (España)`、`Español (Latinoamérica)`、`Italiano`、`Português (Brasil)`、`Polski`、`Türkçe`、`ไทย`。
   - **默认自动跟随游戏语言**：Lua 端实时读取游戏当前语言（`UKismetInternationalizationLibrary` / `BCS_UserSettingsSubsystem`），游戏内切换语言时，悬浮面板界面、状态提示与游戏内酒品/酒诡卡/关键道具名称自动同步切换。
   - **支持手动切换与持久化**：可在悬浮面板标题栏下拉框随时手动切换任意语言或恢复「自动跟随游戏」，偏好自动保存；同时也支持在 `panel/locales/<culture>.json` 放置自定义翻译文件覆盖内置词条。

## 快捷键一览

| 快捷键 | 功能 |
|---|---|
| `F1` / `Insert` | 显示 / 隐藏悬浮控制面板（游戏内随时切换） |
| `F2` | 开关「酒杯明牌透视」 |
| `F3` | 开关「锁定玩家不醉（0 醉酒度）」 |
| `F4` | 梵·醺儿一键拉至「超醉线（上限+12）」 |
| `F5` | 玩家一键设为「差 1 度爆吐（速败进厕所）」 |
| `F6` | 开关「免费无限更改酒单」 |

## 环境要求

- Windows 10 / 11（64 位）
- 《酒鬼女神的酒诡》（Steam 版）
- [UE4SS v4.0.0+](https://github.com/UE4SS-RE/RE-UE4SS/releases)（支持 UE 5.8 的实验版/正式版）
- [.NET 9 SDK](https://dotnet.microsoft.com/download/dotnet/9.0)（从源码编译悬浮面板时必需；若使用预编译包则仅需 .NET 9 Desktop Runtime）

## 安装与使用

1. **准备 UE4SS**：前往 [RE-UE4SS Releases](https://github.com/UE4SS-RE/RE-UE4SS/releases) 下载适用于 UE 5.8 的 `UE4SS` 压缩包，任选其一：
   - 直接解压到游戏目录下的 `PUKEY_GODDESS_SHOT_TRICK\Binaries\Win64\`；或
   - 放到本仓库的 `deps\` 目录中，由安装脚本自动解压。
2. **运行安装脚本**（会自动探测 Steam 游戏目录，并编译与部署插件）：
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\install.ps1
   ```
   若自动探测失败或想手动指定路径 / UE4SS 压缩包：
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\install.ps1 `
     -GameDir "C:\Program Files (x86)\Steam\steamapps\common\PUKEY_GODDESS_SHOT_TRICK" `
     -Ue4ssZip ".\deps\UE4SS_v4.0.0.zip"
   ```
3. **启动游戏**：直接从 Steam 启动《酒鬼女神的酒诡》即可自动加载插件并呼出悬浮面板；游戏关闭后面板自动退出。

## 卸载与临时禁用

- 卸载本插件（保留 UE4SS）：
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\scripts\uninstall.ps1
  ```
- 连同 UE4SS 一并彻底卸载：
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\scripts\uninstall.ps1 -RemoveUE4SS
  ```
- 如仅需临时禁用而不卸载，可在 Steam 游戏「启动选项」中填入 `--disable-ue4ss`。

## 项目结构

```text
├── images/                         # README 运行截图
├── mods/DrunkenGoddessHelper/
│   └── Scripts/
│       ├── main.lua                # UE4SS 游戏内核心逻辑、热键与 IPC 通信
│       └── json.lua                # Lua JSON 编解码器
├── overlay/DrunkenGoddessPanel/    # .NET 9 WPF 暗黑酒吧风多语言悬浮面板源码
│   └── Locales/                    # 15 门语言本地化字典
└── scripts/
    ├── install.ps1                 # 编译与安装脚本
    └── uninstall.ps1               # 卸载脚本
```

## 免责声明

- 本项目仅供单机个人学习与休闲体验，**不包含任何游戏本体文件、游戏美术/音频素材或 UE4SS 第三方二进制文件**，请支持正版游戏。
- 使用进度/存档修改功能前，建议先自行备份游戏存档。

## 开源协议

本项目基于 [MIT License](./LICENSE) 开源。
