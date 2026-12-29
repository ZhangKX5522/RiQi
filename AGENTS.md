# 日砌 · Tessera —— 工程说明（给后续开发 Agent）

> 美学已定调。**请在既有设计语言内实现功能，不要另起风格。**
> 设计指南（必读）：[`../HabitApp_Design_Guide.md`](../HabitApp_Design_Guide.md)
> 产品规划：[`../HabitApp_Feature_Plan.md`](../HabitApp_Feature_Plan.md)

## 工程结构

```
RiQi/
├── project.yml                 # XcodeGen 工程定义（修改后执行 `xcodegen generate`）
├── Packages/RiQiDesign/        # 🎨 设计系统：唯一的美学来源（App 与 Widget 共享）
│   └── Sources/RiQiDesign/
│       ├── Tokens/             # Theme 纸墨夜 · Mineral 矿物十色 · Font.ds* · Space/Radius · Motion
│       ├── Haptics/            # CoreHaptics 触感词汇表
│       └── Components/         # Submerged 浸没 · DayBrick 日砖 · HabitMosaic · Clocks · Texture
├── RiQi/                       # App target
│   ├── App/                    # RiQiApp、RootView（空间导航：今日 ⇄ 墙）
│   ├── Model/                  # HabitSnapshot（UI 契约）、PreviewStore（内存 Mock）
│   ├── Features/
│   │   ├── Today/              # 今日 · 地层（StratumBand 是核心组件）
│   │   ├── Wall/               # 墙 · 一年
│   │   ├── Folio/              # 习惯档案
│   │   ├── Focus/              # 专注（流墨 / 日晷）
│   │   ├── Journal/            # 日记 Sheet
│   │   ├── Compose/            # 新建 Sheet
│   │   └── Settings/           # 外观与触感
│   ├── Shared/                 # GlassDock / GlassIconButton / InkButton / Scroller / Fmt
│   ├── Debug/                  # SnapshotHarness（DEBUG 视觉快照）
│   └── Resources/              # Assets（AppIcon 浅/深/着色、AccentColor、LaunchBackground）
├── RiQiWidgets/                # WidgetKit 扩展（静态示例数据）
└── Tools/
    ├── make_icon.swift         # 生成 App 图标
    └── snapshot.sh             # 视觉快照（无需模拟器）
```

## 构建

```sh
xcodegen generate
xcodebuild -project RiQi.xcodeproj -scheme RiQi -destination 'generic/platform=iOS Simulator' build
./Tools/snapshot.sh     # 渲染 今日/完美日/墙/档案/专注 × 纸/墨/夜 → build/shots/*.png
```

- 最低 iOS 26，Swift 6，默认 MainActor 隔离（`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`）。
- 纯值类型若要在非主线程使用（Widget Provider、SwiftData 等），请标注 `nonisolated`。

## 当前状态

| 已完成（美学定调） | 待实现（交给你） |
| --- | --- |
| 设计系统 Package（全部 Token、触感、签名组件） | SwiftData 模型 + CloudKit 私有同步 |
| 今日地层 / 墙 / 档案 / 专注 / 日记 / 新建 / 设置 的视觉与交互原型 | 用 Repository 替换 `PreviewStore`（保持其对外 API） |
| 捏合缩放的空间导航、zoom 转场 | 周期规则（每周 N 次、隔 N 天）、补卡逻辑、假期模式 |
| App 图标（浅 / 深 / 着色） | 通知、Live Activity / 灵动岛、App Intents、HealthKit、地点自动化 |
| 小组件视觉（小 / 中） | 小组件真实数据（App Group）与交互打卡 |
| DEBUG 视觉快照工具 | 照片附件、分享海报、拖拽排序、量化地层横向拖拽、导出 |

## 美学守则（违反即返工）

1. **不加 Tab Bar，不做圆角卡片堆叠。** 新功能以"从当前深度放大进入的浮层"出现（zoom 转场 / Sheet）。
2. **颜色只来自 Token**：中性色用 `@Environment(\.theme)`，习惯色只能是 `Mineral`，特殊色只有 `Color.dsGold`。禁止硬编码颜色、禁止自由取色器。
3. **被颜色浸没的文字用 `mineral.deep`**，不用白色；完成态不加删除线、不变灰。
4. **Liquid Glass 只用于控件**（Dock、圆钮、控件组），绝不用于地层 / 内容。
5. **动画只用 `Motion` 里的四种弹簧**；**每个状态变化配一个 `Haptics` Cue**，不叠加。
6. **字体只用 `Font.ds*`**；New York（serif）只出现在日期、日记、档案标题、海报。
7. **金色稀缺**：只用于完美日、补卡 / 假期 / 中断的金线、最佳纪录、海报印章。
8. **文案**：陈述不感叹、不制造愧疚、无 emoji、无感叹号（见指南第十一章）。
9. 每个 Sheet / FullScreenCover 根视图调用 `.dsThemeRoot()`。
10. 视觉改动后运行 `./Tools/snapshot.sh` 并检查纸 / 墨 / 夜三套主题。
