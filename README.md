
# 欢乐西游单机版维护源码

当前快照对应普通版 v217，记录单机玩法、界面接入和打包所需的本地改动。

- [单机 Lua 源码](src/assets/luaScript/offline)包含本地存档、竞技场、帮战、普天同庆、重走西天路、三界讨伐、法宝和佛法等功能。
- [客户端接入补丁](patches/client-v217.json)记录 v216 到 v217 的现有界面、战报和版本号改动。
- [Android 刷新率源码](android/refresh-rate)记录 v216 的 144 Hz 请求逻辑。实际刷新率取决于 Android 和设备支持的显示模式。

## 本地构建

准备原工程已核验的普通版 v216 或 v217 APK。仓库需要该本地底包提供游戏运行资源、原有客户端文件和原生库。底包、密钥、存档及联机账号资料由各自持有人管理。

使用 Python 3.11 或更新版本生成未签名 APK。示例中的底包路径替换为本机路径，输出文件名应尚未存在。

```powershell
python tools/build_apk.py --base "D:/apk/欢乐西游耄耋大帝版-v216.apk" --out "hlxy-v217-unsigned.apk"
```

需要覆盖安装时，使用与原安装包相同的证书对齐并签名。普通版包名为 `com.offline.west.beginner10x`，存档文件为 `offline-beginner-save-v1.lua`。

## 维护范围

三界讨伐使用本地助战阵容和本地难度曲线。地藏王·业海慈尊沿用原佛法和进化流程。金吒的卡牌配置仍待核对。
