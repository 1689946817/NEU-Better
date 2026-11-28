# 前台预约助手 Implementation Plan
> For agentic workers: use superpowers:executing-plans.

Goal: 增加 Android 前台定时预约助手，保持官方校验和现有界面。
Architecture: 配置模型与加密存储、官方网页脚本适配、BookingPage 状态机分离。
Tech Stack: Flutter、现有 secure storage、Android WebView。
Spec: ../specs/2026-11-25-booking-assistant.md

## Global Constraints
仅官方预约域执行；1–5 同行人；不自动支付；不提交真实测试订单；采用现有主题。

## Review Focus
日期不符、空场次、脚本输入注入、重复提交、离开前台与网络结果未知均停止或有界等待。

- [x] 先写模型边界和 JS 适配测试，确认失败。
- [x] 实现配置、加密保存、精确选择和官方函数调用；测试通过。
- [x] 接入原预约页、前台倒计时和保持亮屏；补充窄屏界面测试。
- [x] 静态检查、针对性测试、打包检查及手机只读/不提交验收。

验证记录：28 项针对性 Flutter 测试、JS 适配边界测试和静态分析通过。AOT、APK 包名及版本 0.3.3+4 检查通过，覆盖安装成功。手机配置页与原主题协调。最终独立复核通过。官方网页当前需要重新登录；真实放场及创建订单仍待验证，未创建真实预约或付款。
