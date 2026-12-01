# 菜单栏逐字歌词：CoreText 绘制与排版缓存

## 背景

优化前的绘制和排版路径有两处重复工作：

- 每次绘制都会新建“未唱”和“已唱”两份 `NSAttributedString`，再对每个字形片段分别裁剪并 `draw(at:)`。
- 每次播放位置采样更新都会重新计算整行的分段、字形偏移和宽度（多次 `NSAttributedString.size()`），即使歌词行没有变化。

## 本次改动

绘制（[KaraokeStatusTitleView](../../Sources/AppleMusicLyrics/UI/MenuBar/KaraokeStatusTitleView.swift) 的 `drawLine`）：

- 改用 `CTLine` 排版和 `CTLineDraw` 绘制。前景色通过 `kCTForegroundColorFromContextAttributeName` 取自绘制上下文。
- 把所有“未唱”区域和“已唱”区域分别合成一条裁剪路径，各绘制一次，不再按片段、按字形逐个裁剪。
- 保留原有的 `hasWordTiming` 分支：没有逐字时间戳且未开启“模拟逐字推进”时，整行以高亮色绘制；有分段但没有字形时，整行以未唱色绘制。

排版缓存：

- 新增 `PreparedLine`，缓存文本、尺寸、`CTLine`、分段和前缀宽度，缓存键为（歌词行、是否暂停、字数上限）。同一行歌词的后续采样直接复用。
- 播放中，在主队列空闲时预先排版下一行；换行时若下一行的缓存与当前请求一致，直接取用。暂停或没有下一行时丢弃预排版结果。
- [MenuBarController](../../Sources/AppleMusicLyrics/MenuBarController.swift) 的 `updateKaraokeProgress` 把下一行传给视图。
- 删除 `measuredWidth` / `measuredHeight`，尺寸来自缓存。

## 实测

没有单独测量。这次改动没有隔离的 CPU 数据，复测口径：同一首逐字歌词、相同歌词时间窗、相同显示器和浮窗状态；记录主进程与 WindowServer 的 CPU（100% 对应一个逻辑核），对比本提交前后。

## 尚未验证

- 本提交只通过了编译和单元测试，没有与旧绘制结果做逐像素对比。
- 翻转视图下的基线位置（`origin.y + font.ascender`）、`textMatrix` 的 Y 轴翻转需要肉眼确认，包括中日文、emoji、半角混排。
- 暂停前缀 `⏸ ` 下的高亮裁剪位置。
- 预排版放在 `DispatchQueue.main.async` 中，意味着它仍然占用主线程，只是不占换行那一帧；是否真正降低了换行帧耗时没有测量。
