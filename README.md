# NeteaseLyricsSource

网易云音乐 CarPlay 歌词源插件，**必定与 [CarPlayLyrics](https://github.com/LukChard16/CarPlayLyrics) 配套使用，两者缺一不可**。

这是一套两插件协同工作的歌词方案：

| 插件 | 角色 | 当前配套版本 |
|---|---|---|
| `NeteaseLyricsSource`（本仓库） | **数据源端**：注入网易云音乐，把当前句与下一句歌词（含 SEP 分隔符与末句占位）写进系统 `nowPlayingInfo` 的 `title` | 1.0 |
| `CarPlayLyrics` | **显示端**：读取系统播放信息，在 CarPlay 首页显示两行、全屏播放页显示三行歌词，当前句放大高亮、前后句弱化，适配深色模式 | 3.2.1 |

**单独安装任意一个都无法显示 CarPlay 歌词**：只有歌词源而没有显示端，CarPlay 上不会出现歌词；只有显示端而没有歌词源，系统播放信息里没有歌词数据可读。必须两个同时安装、版本配套。

## 当前版本：1.0

首个正式版（相对 `0.6-probe3` 去日志、去探测残留，功能完全等价）：

- 全删发送侧日志系统（`SrcLog`、限流状态、日志调用与仅供日志的头文件），正式版不再创建 `Documents/CPYRCProbe_Source.log`，二进制无任何日志字符串。
- 删除 `cptest_flag` / `cptest_data` 两个历史探测 key 注入，并简化 `NPBuildTitle` 的纯日志输出参数。
- 红线一字未动：SEP token 轮换表、末句占位 `U+034F`（CGJ）、`title` 构造 `cur + SEP + \n + next`、原生 objc runtime swizzle（不链接 libsubstrate，可与 VIP 插件共存）、异常原样透传不影响网易云。

配套显示端 CarPlayLyrics 3.2.1 同样物理删除了全部日志代码，**两端正式版均零日志、零 IO**，因此出现对账问题时没有日志可看：可直接读取系统 `nowPlayingInfo.title` 的原始值（含 SEP token 与末句占位 `U+034F`）确认发送端写入是否正确，再对照 CarPlay 显示判断显示端表现。

## 环境与依赖

- iOS 15.0 及以上
- Theos（roothide 方案）
- `mobilesubstrate`
- 配套插件：`CarPlayLyrics` 3.2.1（必需）

## 源码结构

| 文件 | 说明 |
|---|---|
| `Tweak.xm` | 插件主体实现（歌词采集与 `nowPlayingInfo` 写入） |
| `Makefile` | Theos 构建配置（roothide，arm64e） |
| `control` | Debian 包元信息 |
| `NeteaseLyricsSource.plist` | 注入目标 Bundle：`com.netease.cloudmusic` |

## 构建

在配置好 Theos 与 roothide 工具链的环境下执行：

```bash
make FINALPACKAGE=1
```
