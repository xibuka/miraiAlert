# Mirai Alert

为未来的某一天设置一次性闹钟。支持 iPhone 和 iPad，提供英文、简体中文和日文界面。

<p>
  <img src="screenshot/Upcoming.png" width="270" alt="首页显示下一个闹钟的日期、倒计时和开关">
  <img src="screenshot/Editor.png" width="270" alt="编辑页面显示时间、快捷日期和日历">
</p>

## 使用

- 点右上角的加号，选择未来的日期和时间，填写备注，点铃声名称试听。默认时间约为一小时后。
- 可以只保存不提醒。这样的闹钟始终保持关闭，授权后也需要手动启用。
- 顶部展示最近一次已安排的闹钟。长按列表项可以复制，左滑可以删除。过期记录可以复用或批量清空。
- 小组件显示下次响铃时间，点击打开相应记录。快捷指令中的「创建闹钟」接受日期时间和可选备注。
- 齿轮菜单提供可选的 iCloud 同步，默认关闭。变更在应用下次冷启动时生效。启用后闹钟、备注和开关状态一起同步，各设备分别请求系统权限，可能在多台设备上响铃。同步有延迟，重要闹钟请在目标设备打开应用确认。

## 构建与测试

最低部署版本为 iOS 18.0。使用带 iOS 26.1 或更新 SDK 的 Xcode，打开 `MiraiAlert.xcodeproj`，选择共享的 `MiraiAlert` Scheme。项目没有第三方包。

```sh
xcodebuild -project MiraiAlert.xcodeproj -scheme MiraiAlert \
  -destination 'generic/platform=iOS Simulator' build

xcrun simctl list devices available
xcodebuild -project MiraiAlert.xcodeproj -scheme MiraiAlert \
  -destination 'platform=iOS Simulator,name=iPhone 17e' \
  -parallel-testing-enabled NO test
```

按本机已安装的模拟器替换设备名。单元测试覆盖时间、状态、失败恢复、模型升级和真实音频文件。界面测试使用隔离的数据库和模拟调度器，详见 [测试说明](MiraiAlertUITests/README.md)。

## 调度与存储

- iOS 26 起使用 AlarmKit 的固定日期闹钟、系统界面和五分钟稍后提醒。iOS 18 使用本地通知，前台有停止和延后按钮，后台可从通知操作延后。普通通知受系统通知设置、静音和专注模式影响。
- 时间以固定时刻保存，跨时区后显示当地对应时间。快捷日期按当地日历计算，遇到不存在的夏令时时刻会提示重新选择。
- `AlarmService` 串行处理变更，核对数据库与系统请求。编辑时优先提交相同 UUID 的新请求，保存失败后按持久化数据恢复。调度失败可下拉刷新或重试。
- V1 原始模型保留用于轻量迁移。旧记录没有明确授权标记且没有待发送请求时，显示「请手动启用」。有旧请求时，AlarmKit 授权并成功接收替代请求后再移除旧通知。
- SwiftUI 编辑器持有值类型草稿。调度层不持有 Core Data 对象。Widget 仅共享 UUID 和时间，不共享备注。
- 五种原创提示音由 Sound 生成，打包文件在 `MiraiAlert/Resources/Sounds`。

## 签名和发布检查

主应用标识为 `blog.wenhan.MiraiAlert`，Widget 扩展为 `blog.wenhan.MiraiAlert.MiraiWidget`。真机和分发构建需要开发团队的签名配置与以下标识一致。

| 能力 | 标识与用途 |
|---|---|
| App Groups | 主应用与扩展共用 `group.blog.wenhan.MiraiAlert` |
| iCloud / CloudKit | 主应用使用 `iCloud.blog.wenhan.MiraiAlert` 的私有数据库 |
| Push Notifications 与后台远程通知 | Core Data 接收 CloudKit 变更 |
| AlarmKit | 用途说明位于 `Config/App.plist` 及本地化资源 |

发布前在签名真机上验证下列场景。

- iOS 18 通知权限的允许、拒绝和重新授权，前台、后台及锁屏提醒和五分钟延后。
- iOS 26 及以上的静音、专注模式、停止、稍后提醒、灵动岛和重启后响铃。
- 两台登录同一账号的设备上启用 iCloud，核对新增、修改、关闭和删除。发布前核对 CloudKit 生产环境架构。
- 检查小组件刷新、深链接、Siri 创建及中文和日文显示，使用不同的系统时间格式和动态字体。
