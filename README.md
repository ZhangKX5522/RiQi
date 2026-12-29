# 日砌 · Tessera

> 一日一砖，逐层沉积；偶有断处，以金缮修之。

面向 iOS 26+ 的原生极简习惯追踪应用（Swift 6 / SwiftUI / SwiftData / WidgetKit / ActivityKit）。以「地层浸没」「年墙沉积」「金缮」为核心隐喻，抛弃传统的卡片堆叠与底部 Tab Bar，在空间缩放的单一平面上记录每一天的节律。

---

## 视觉预览

| 今日 · 纸（浅色） | 今日 · 墨（深色） | 一年 · 墙 |
| :---: | :---: | :---: |
| <img src="docs/screenshots/today-paper.png" width="240" alt="今日纸主题" /> | <img src="docs/screenshots/today-ink.png" width="240" alt="今日墨主题" /> | <img src="docs/screenshots/wall-paper.png" width="240" alt="一年墙" /> |

| 习惯档案 | 流墨专注 | 年度海报 |
| :---: | :---: | :---: |
| <img src="docs/screenshots/folio-paper.png" width="240" alt="习惯档案" /> | <img src="docs/screenshots/focus-ink-ink.png" width="240" alt="流墨专注" /> | <img src="docs/screenshots/poster-annual-paper.png" width="240" alt="年度海报" /> |

---

## 核心特性

- **纸 · 墨 · 夜三套主题与双套矿物十色**
  - 全部色彩来自设计系统 Token，浅色「纸」为清透淡彩矿物釉、深色「墨 / 夜」为沉静低眩光暗漆，浸没文字采用同色相高对比墨色（WCAG AAA）。
- **Anthropic Serif Web + Noto Serif SC 混排字阶**
  - 拉丁与等宽数字采用 Anthropic Serif Web，中文级联至思源宋体（Noto Serif SC Medium / SemiBold / Bold），全链路统一排版秩序。
- **单日地层与空间缩放导航**
  - 单日地层内置本周七日微砖与月度累计，点击右侧圆圈径向注墨打卡，点击地层其余区域直达习惯档案；双指捏合或点击底部 Liquid Glass 操作岛在「今日 ⇄ 一年墙」间顺滑缩放。
  - 地层下方接入 [gushici](https://github.com/xenv/gushici)（`v1.jinrishici.com/all.json`）每日一句古诗词题记，轻点静换一首，离线自带精选诗词库回退。
- **四种习惯形态与五种弹性周期**
  - 支持普通打卡、量化（支持横向拖拽直调数值）、多步清单、戒除；支持每天、每周 N 次、每月 N 次、指定星期、每隔 N 天、单习惯假期 / 全局休息日与金缮补卡。
- **专注模式、灵动岛与系统生态**
  - 「流墨 / 日晷」双视觉计时器（番茄钟 / 倒计时 / 正计时）与程序合成白噪音（雨声 / 炉火 / 纸页 / 钵音）。
  - Live Activity 灵动岛紧凑计时、交互式桌面 / 锁屏小组件（小 / 中 / 大 / 锁屏圆与矩）、控制中心快捷打卡、App Intents / Siri、HealthKit 联动、地理围栏自动化、Face ID 锁与 JSON / CSV / 旧版习惯数据导入导出。

---

## 工程结构

```text
RiQi/
├── project.yml                  # XcodeGen 工程配置
├── Packages/
│   ├── RiQiCore/                # 领域引擎、SwiftData 模型、备份编解码、Widget 桥接与单元测试
│   └── RiQiDesign/              # 设计系统：纸墨夜主题、双套矿物十色、字体级联、CoreHaptics、签名组件
├── RiQi/                        # iOS 主 App（Today / Wall / Folio / Focus / Journal / Compose / Poster / Settings）
├── RiQiWidgets/                 # WidgetKit 桌面与锁屏小组件、Live Activity 灵动岛、Control Center
└── Tools/
    ├── make_icon.swift          # App 图标生成脚本
    └── snapshot.sh              # 无模拟器 Mac Catalyst 三主题视觉快照脚本
```

---

## 构建与测试

### 环境要求
- macOS 26+ / Xcode 26+
- iOS 26.0+ 部署目标（Swift 6.0，默认 MainActor 隔离）
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)（修改 `project.yml` 后使用）

### 常用命令

```sh
# 1. 生成 Xcode 工程（如修改了 project.yml）
xcodegen generate

# 2. 运行 RiQiCore 单元测试
swift test --package-path Packages/RiQiCore

# 3. 编译 iOS 模拟器版本
xcodebuild -project RiQi.xcodeproj -scheme RiQi \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build

# 4. 生成 24 张纸 / 墨 / 夜视觉快照（输出至 build/shots/）
./Tools/snapshot.sh
```

### 真机签名运行
在 Xcode 打开 `RiQi.xcodeproj`，于 `RiQi` 与 `RiQiWidgets` 两个 Target 的 **Signing & Capabilities** 中选择你自己的 Apple Developer Team（或命令行传入 `DEVELOPMENT_TEAM=<YOUR_TEAM_ID>`）即可安装至真机。

### Release 安装包说明
[Releases](../../releases) 中附带的 `RiQi-1.0.0-unsigned.ipa` 为**未签名 Release 包**（不含个人证书与描述文件），可使用个人 Apple 开发者账号重签或通过 AltStore / SideStore 等侧载工具安装。

---

## 相关文档
- 设计指南：[HabitApp_Design_Guide.md](HabitApp_Design_Guide.md)
- 产品规划：[HabitApp_Feature_Plan.md](HabitApp_Feature_Plan.md)
- 工程规范：[AGENTS.md](AGENTS.md)
