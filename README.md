# 灵动岛皮卡丘（越狱插件）

SpringBoard 注入式插件：在灵动岛边框上跑一只 2D 皮卡丘，贴着真实岛边框绕圈，岛被音乐/录屏/来电撑大时跑道一起变。设置里可开关、调跑步快慢、调大小。

- 包名：`com.jiboteng.islandpika`
- 显示名：灵动岛皮卡丘
- 适配：iOS 16.0–17.3.1（带灵动岛机型）
- 作者：季伯腾

## 出包

```sh
make clean package THEOS_PACKAGE_SCHEME=rootless   # 无根
make clean package THEOS_PACKAGE_SCHEME=roothide   # 隐根
```

CI：push 到 main 后由 GitHub Actions 自动编译两种引擎并重签，产物名 `IslandPika-<版本>-test-rootless.deb` / `-test-roothide.deb`。
