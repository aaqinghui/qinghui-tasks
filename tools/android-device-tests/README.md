# Android 优化包设备验收

该模块生成独立的 instrumentation APK，用于黑盒测试启用 R8 的
`app-release.apk`。测试 APK 自己携带 Kotlin、AndroidX Test 和 JUnit，
不依赖被测试应用的混淆映射。

```bash
./gradlew :app:assembleRelease :device-tests:assembleDebug
adb -s emulator-5556 install -r app/build/outputs/apk/release/app-release.apk
adb -s emulator-5556 install -r -t \
  tools/android-device-tests/build/outputs/apk/debug/device-tests-debug.apk
adb -s emulator-5556 shell am instrument -w \
  -e class com.qinghui.tasks.DevicePerformanceTest \
  com.qinghui.tasks.devicetests/androidx.test.runner.AndroidJUnitRunner
```

测试会临时写入 500 条 `device-performance-*` 任务，结束或失败时在 `finally`
中删除。性能日志标签为 `QinghuiDevicePerformance`。
