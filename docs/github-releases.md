# GitHub 更新发布

## 首次配置

仓库为 1689946817/NEU-Better；应用和插件更新均指向本 fork。Android 包名固定为 com.neubetterpro.neu_better_pro.bookingtest。现有安装使用的证书 SHA-256 为 7e37d90feac9b5bfb2c1da2a47661a3ee5c15c13bced11c41f3e6e4de6c419a6，后续发布必须保持一致。

发布签名通过仓库 Actions Secrets 保存：ANDROID_KEYSTORE_BASE64、ANDROID_KEYSTORE_PASSWORD、ANDROID_KEY_ALIAS、ANDROID_KEY_PASSWORD。私钥不进入公开代码；CI 缺少签名配置会停止发布，不能用临时生成的签名替代。原始本机密钥应离线备份。

## 发布下一版

1. 同步提高 pubspec.yaml 的版本名和构建号、ReleaseConfig.version、版本测试与 README，并提交到 master。
2. 在 Actions 运行 Publish Android update，填写版本标签；或推送相同版本标签。发布仅接受 v数字.数字.数字，且必须与代码一致。
3. 流水线执行静态检查、完整 Flutter 测试、预约及登录保护脚本检查，再构建 Android arm64 包。
4. 校验包名、版本、签名和编译产物，生成 SHA256SUMS 与 release-metadata.json。
5. 上传到草稿 Release，完整后才公开并标记 latest。已有公开版本拒绝覆盖；出错应修复后发布更高版本。

## 手机如何收到更新

应用启动且开启自动检查时请求本仓库的 latest Release；设置内也可手动检查。发现更高版本后提示下载，并由用户确认系统安装。不是系统级即时消息推送，也不会静默安装。

优先使用 GitHub 下载地址，提供无需个人令牌的官方资产 API 备用入口和现有网络备用通道。每个入口都会检查安装包完整性；服务器返回 JSON 或错误网页不会作为安装包使用。连接失败单独提示，不冒充已是最新。

当前发布 Android arm64；未提供 Windows 包时，界面明确提示当前平台没有安装包。学校账号、校园卡会话、预约信息和本机待办不上传 GitHub。
