# AI Boardroom

一款本地优先的安卓文字狼人杀。真人玩家与 11 名由 OpenAI 兼容 API 驱动的 AI，在 12 人标准局中完成发言、技能、投票和阵营对抗。

## 当前能力

- 固定板子：4 狼人、4 平民、预言家、女巫、猎人、守卫
- 报名与竞选发言分离，警长决定顺/逆时针并末置位发言
- AI 夜间行动、发言、投票和结算自动推进，只在真人必须决策时暂停
- 公开发言后保留阅读停留；仅存活真人狼人可在白天主动自爆
- 狼队 AI 夜间共享队友已经提交的刀人建议，避免互不知情地分票
- 模型按阶段提交最小 JSON；非法行动会修复一次，再使用确定性安全兜底
- 投票完成后公开逐人票型与 1.5 票计票，并永久保存在历史中
- 完整昼夜流程、警徽处理、遗言、猎人开枪、狼人自爆和屠边胜负
- 纯 Dart 规则状态机，AI 只能提交经过引擎校验的结构化行动
- 每个 AI 只收到该座位依法可见的身份、队友、私密结果和公开历史
- OpenAI 兼容 `/chat/completions` 接口，支持多配置池、模型、温度、超时和 HTTP 本地模型开关
- API Key 保存在 Android Keystore；配置、进行中对局和历史记录保存在本地 SQLite
- 每次行动后自动存档，可退出后继续或主动放弃
- 夜间安全投影不显示其他角色、行动者、内部阶段或完成进度
- 暗夜议会黑金圆桌界面，竖屏优先

## 开发环境

- Flutter stable 3.44 或兼容版本
- JDK 17
- Android SDK 36

```powershell
flutter pub get
flutter analyze
flutter test
flutter run
```

构建可安装 release APK：

```powershell
flutter build apk --release
```

产物位于 `build/app/outputs/flutter-apk/app-release.apk`；可安装的试玩 APK 通过 GitHub Pre-release 附件提供，不提交进 Git 历史。

## API 配置

在应用的“AI 配置池”中填写：

- Base URL，例如 `https://api.openai.com/v1`
- API Key
- 模型名称
- 温度与超时时间

应用会自动补全 `/chat/completions`。默认拒绝明文 HTTP；只有显式开启高级开关后，才能连接可信局域网中的本地模型。

## 规则口径

- 守卫可守自己，但不能连续两夜守同一目标
- 同守同救仍然死亡
- 女巫首夜可自救，同一夜不能同时使用解药和毒药
- 猎人被毒死亡时不能开枪
- 好人消灭全部狼人获胜；狼人使平民或神职任一边全部出局即获胜

首版不包含真人联机、账户、云同步、语音、支付、平台统一 API 额度和 iOS。
