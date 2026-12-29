import SwiftUI

/// 全 App 只用这四种弹簧。
public enum Motion {
    /// 干脆、跟手：按下缩放、Toggle
    public static let press = Animation.spring(duration: 0.22, bounce: 0)
    /// 稳、略带余韵：布局变化、展开、重排、撤销
    public static let settle = Animation.spring(duration: 0.42, bounce: 0.12)
    /// 饱满、有弹性：打卡注墨、达成目标
    public static let reward = Animation.spring(duration: 0.55, bounce: 0.32)
    /// 缓慢优雅：数字滚动、图表入场、空间缩放
    public static let drift = Animation.spring(duration: 0.9, bounce: 0)
}
