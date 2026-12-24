# Mirai Alert

SwiftUI app for one-time alarms. See [README](README.md) for setup, signing and device checks.

- Open `MiraiAlert.xcodeproj` and use the shared MiraiAlert scheme. Deployment target is iOS 18.0. Use an SDK with AlarmKit 26.1 or later.
- App ID is `blog.wenhan.MiraiAlert`. The project uses synchronized source groups. Shared sources and strings compile into both the app and the WidgetKit extension.
- Keep changes to scheduling and persistence in the main-actor AlarmService. Pass AlarmModel values across async calls. Test through AlarmScheduler.
- Preserve V1 of the data model. MiraiAlertV2 is current. Update migration coverage when making schema changes.
- Version 1.2 stores alarms locally. Widget snapshots include only UUIDs and dates.
- Run both MiraiAlertTests and MiraiAlertUITests. The latter requires a simulator or device. Never reset the user's alarm database for an automated test.
