# PhoneAgent Flutter 开源源码版

本目录是独立的 Flutter 客户端源码副本，包含 Flutter、Web 和 Android / iOS 的原生接入代码。可用本地配置验证客户端，再按需要对接自有服务。

## 本地运行 Web

使用根目录 `.flutter-version` 和 `.dart-version` 指定的工具链。在项目根目录运行：

```sh
flutter pub get --enforce-lockfile
flutter run -d chrome --dart-define-from-file=config/device-defines.example.json
```

模板中的业务接口地址留空。要联调，复制模板为忽略的 `config/device-defines.json`，设置自有环境的 Agent、SDK、Runtime 地址，再将启动命令指向新文件。生产及 Release 配置继续要求 HTTPS。业务服务、设备授权、短信、支付、更新和可信来电需要独立的运营配置。

使用 `node scripts/web/dev-server.mjs` 启动本地代理时，通过 `PHONEAGENT_WEB_API_URL` 指定 API 上游，并按需设置 `PHONEAGENT_WEB_TRANSLATION_DEFAULT_URL`、`PHONEAGENT_WEB_TRANSLATION_US_URL` 和 `PHONEAGENT_WEB_TRANSLATION_JP_URL`。请求对应的上游地址为空时，代理返回 HTTP 503。

## Android 与 iOS

- Android 原生实现直接引用实人认证和可信来电的 SDK。按供应商授权把 AAR 放入 `android/app/libs/identity/` 和 `android/app/libs/trusted_caller/`，必要的可信来电运行库放入 `android/app/libs/trusted_caller/runtime/sdk.jar`。这些路径已忽略。公开版默认使用示例应用 ID 和本机 Debug 签名，Release 签名由集成方自行配置。
- iOS 原生实现直接引用实人认证框架和可信来电框架。获授权后，按 Podspec 把对应版本放入 `ios/IdentityCaptureSDK/Vendor/`、`ios/TrustedCallerSDK/Vendor/`，相关 SDK 资源由集成方另外取得。macOS 上需设置自己的签名团队、Bundle ID、扩展、APNs 和 Associated Domains 配置。可在已忽略的 `ios/Flutter/Local.xcconfig` 中设置 `PHONEAGENT_DEVELOPMENT_TEAM` 和邀请地址。示例环境值不提供对应的云服务。
- 原生源码按原样保留，仍有四个原生文件包含原环境域名，涉及邀请链接、可信来电 SDK 及相关测试。若对外发布要求移除全部内部域名，这四处需要在发布前确认处理方式。

## 源码许可

本副本沿用原仓库的 [Apache License 2.0](LICENSE) 文本。第三方组件的权利及许可范围见 [第三方声明](THIRD_PARTY_NOTICES.md) 及各组件的许可文件。
