# 发布检查

1. 对照 pubspec.yaml 核对应用版本和递增的 Android 构建号。确认隐私文档与实际权限、依赖、处理流程一致，重大协议变动时递增 ConsentGate 使用的 policyVersion。
2. 按 README 配置本机签名，运行静态分析、测试与正式构建。不把签名材料上传到仓库或 Release。
3. 使用 Android SDK 的 apksigner 验证 APK，用 jarsigner 验证 AAB，核对签名证书和合并后的权限。真机检查授权、撤回、预览闪帧、前后摄像头、保存和录像。
4. 以版本标签发布签名 APK 和 SHA-256 校验文件。AAB 单独留给应用商店。使用 Play 应用签名时，先确认商店分发证书与直接安装 APK 的升级兼容性。
5. 在目标商店核验开发者主体及公开联系方式。检查 [隐私政策](https://github.com/blemonader/OddCam/blob/main/PRIVACY.md) 在目标地区无需登录、可持续访问。若无法满足，请先将同一政策部署到可访问的静态网站。完成商店要求的数据安全表单、内容分级、测试及截图，按地区核实备案与法律义务。
6. iOS 构建、签名、隐私清单及设备验证需在 macOS 上另行完成。本次 Android 发布不包含 iOS 上架。

参考 [Google Play 用户数据政策](https://support.google.com/googleplay/android-developer/answer/10144311)、[Android 应用签名](https://developer.android.com/studio/publish/app-signing) 和 [App Store 审核指南](https://developer.apple.com/app-store/review/guidelines/)。
