# FlutterNotePad

<p align="center">
  <img src="assets/images/logo.png" width="128" height="128" alt="FlutterNotePad Logo">
</p>

<p align="center">
  <strong>跨平台轻量级文本编辑器</strong>
</p>

<p align="center">
  <a href="https://github.com/linfon18/FlutterNotePad/releases">
    <img src="https://img.shields.io/github/v/release/linfon18/FlutterNotePad?style=flat-square" alt="Release">
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/github/license/linfon18/FlutterNotePad?style=flat-square" alt="License">
  </a>
  <a href="https://flutter.dev">
    <img src="https://img.shields.io/badge/Flutter-3.24+-blue?style=flat-square&logo=flutter" alt="Flutter">
  </a>
</p>

---

## ✨ 功能特性

- 📝 **跨平台文本编辑** - 支持 Windows、macOS、Linux、Android 和 Web
- 💾 **自动保存** - 默认开启，可按 15 秒 / 30 秒 / 1 分钟 / 5 分钟间隔自动保存已打开的文件；关闭或切换文件时自动落盘，未命名文档与 Web 端自动记录恢复快照
- 🕘 **历史修改** - 按文档保留最近 40 个版本，支持时间与内容预览、查看全文、一键恢复、删除与清空；保存/自动保存/打开文件自动记录，恢复前自动备份当前内容，`Ctrl/Cmd + Shift + H` 打开
- 🪶 **轻量便携模式** - 设置面板或 `Ctrl/Cmd + Shift + E` 一键开关，状态栏「轻量」标签可点击关闭：关闭玻璃模糊、阴影、悬停缩放和过渡动画，降低背景图解码分辨率，适合低配设备与省电场景
- 🚀 **便携体积优化** - 移除未使用依赖与空资源；Android 启用 R8 压缩、资源裁剪、按 ABI 拆包与 Dart 混淆，安装包更小、启动更快
- 🔧 **稳定性与性能深挖** - 设置高频写入合并、主题仅在相关设置变化时重建、高频设置 UI 即时响应、光标行列增量计算、JSON 高亮缓存、C# 跨行注释/逐字字符串高亮、启动背景图加载修复、Dart 类生成标识符与转义修复
- ✨ **丝滑动画体系** - 德芙丝滑曲线、淡入缩放弹窗、按钮悬停微缩放、主题图标旋转过渡、搜索计数切换动画；轻量模式或系统「减少动效」时自动降级为瞬时切换
- 🧊 **液态玻璃材质（可选，Shader 真实折射）** - 默认关闭；开启后由自定义 GLSL 着色器在 GPU 上逐像素演算：圆角 SDF 边缘法线折射、RGB 色散、菲涅尔高光、边缘压暗与内沿提亮；Impeller 通过 `ImageFilter.shader` 直接采样实时背景，Skia（Windows/Linux/macOS）通过画布着色器采样背景快照同样运行真实折射，Web 自动回退模糊玻璃；叠加渐变镜面描边、内圈倒角高光、左上径向高光、斜向高光带、底部厚度暗角与鼠标流光；支持 `BackdropGroup` 共享采样、滤镜缓存、重绘隔离、轻量模式降级
- 🌐 **Web 稳定性** - 照片背景在 Web 端自动回退为渐变并提示，避免不支持的本地文件访问；JSON 预览支持滚动查看长内容
- 📚 **最近打开记录** - 保存最近 10 个文件，支持快速打开、移除单条或清空历史
- 📈 **文档统计** - 行数、字符数、单词数、段落数与预计阅读时间
- ⚡ **深度性能与内存优化** - 预览按需保留、高亮缓存自动释放、背景图缓存回收、超大高亮自动降级、大文件异步解码
- 🔄 **Markdown 分屏同步预览** - 编辑区与预览区双向同步滚动，输入实时刷新
- 📄 **全面 Markdown 解析** - GitHub Web 扩展集、任务列表、表格、脚注、删除线、Emoji、提示块、本地/网络/Data URI 图片
- 🔍 **查找与替换** - 支持大小写、全字匹配、替换当前与全部替换、快捷键 `Ctrl+F` / `Ctrl+H`
- 🎯 **转到行** - 快速跳转到指定行号并平滑滚动，`Ctrl+G`
- ⌨️ **完整快捷键** - 新建、打开、保存、撤销、重做、查找替换、跳转行、字体缩放、全屏、液态玻璃、主题切换等
- 🎨 **自定义主题与流畅动画** - 主题切换过渡动画、按钮悬停微动效、加载与状态动画
- 🌓 **主题切换** - 深色/浅色/自动（跟随系统）三种模式
- 🖥️ **窗口增强** - 全屏（F11）、窗口置顶、最小化/最大化/关闭保存确认
- 🌐 **多编码读写** - UTF-8 / UTF-8 BOM / UTF-16 LE/BE / GBK / Latin-1 自动检测并保持编码保存，支持手动切换保存编码
- 🗂️ **更广文本范围** - 支持 60+ 编程/配置/文档扩展名，自动识别二进制文件并安全拦截
- 🪵 **日志高亮** - error/warn 关键字着色显示
- 📊 **JSON 工具** - 格式化、压缩、验证、Dart 类生成
- 🔷 **C# 语法高亮** - 完整的 C# 语法支持
- 📦 **大文件优化** - 异步流式解码避免界面卡顿、加载竞态保护
- 🛡️ **保存确认** - 新建、打开、关闭窗口前提示保存

## ⌨️ 快捷键

| 快捷键 | 功能 |
|--------|------|
| `Ctrl/Cmd + N` | 新建文件 |
| `Ctrl/Cmd + O` | 打开文件 |
| `Ctrl/Cmd + S` | 保存文件 |
| `Ctrl/Cmd + Shift + S` | 另存为 |
| `Ctrl/Cmd + Z` | 撤销 |
| `Ctrl/Cmd + Y` / `Ctrl/Cmd + Shift + Z` | 重做 |
| `Ctrl/Cmd + X / C / V / A` | 剪切 / 复制 / 粘贴 / 全选 |
| `Ctrl/Cmd + F` | 查找 |
| `Ctrl/Cmd + H` | 查找与替换 |
| `Ctrl/Cmd + G` | 转到行 |
| `Ctrl/Cmd + +` / `-` / `0` | 放大 / 缩小 / 重置字体 |
| `Ctrl/Cmd + Shift + V` | 切换 Markdown 预览 |
| `Ctrl/Cmd + Shift + M` | 切换 Markdown 分屏同步预览 |
| `Ctrl/Cmd + Shift + D` | 切换深色/浅色主题 |
| `Ctrl/Cmd + Shift + L` | 切换液态玻璃效果（默认关闭） |
| `Ctrl/Cmd + Shift + E` | 切换轻量模式（省电 / 低配设备） |
| `Ctrl/Cmd + Shift + H` | 打开历史修改（版本历史） |
| `F5` | 重新加载当前文件 |
| `F11` | 切换全屏 |
| `Tab` / `Shift + Tab` | 缩进 / 取消缩进 |

## 📥 下载安装

### 最新版本

前往 [Releases](https://github.com/linfon18/FlutterNotePad/releases) 页面下载对应平台的安装包。

| 平台 | 下载 | 说明 |
|------|------|------|
| Windows | `FlutterNotePad-Windows-x64.zip` | 解压后运行 `notepad.exe` |
| Android | `app-arm64-v8a-release.apk` / `app-armeabi-v7a-release.apk` / `app-x86_64-release.apk` / `app-release.aab` | 按设备架构选择拆分 APK（arm64 推荐），应用商店分发使用 AAB |
| Linux | `FlutterNotePad-Linux-x64.tar.gz` | 解压后运行 `flutter_notepad` |
| macOS | `FlutterNotePad-macOS.zip` | 解压后运行 `.app` |
| Web | `FlutterNotePad-Web.zip` | 部署到 Web 服务器或本地打开 |

### 系统要求

- **Windows**: Windows 10/11 x64
- **Android**: Android 5.0 (API 21) 及以上
- **Linux**: 支持 GTK3 的 Linux 发行版
- **macOS**: macOS 10.14 及以上
- **Web**: 现代浏览器（Chrome, Firefox, Edge, Safari）

## 🚀 快速开始

### 从源码构建

```bash
# 克隆仓库
git clone https://github.com/linfon18/FlutterNotePad.git
cd FlutterNotePad

# 安装依赖
flutter pub get

# 运行调试版本
flutter run

# 构建发布版本
flutter build windows --release    # Windows
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols     # Android 拆分 APK
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols               # Android AppBundle
flutter build linux --release      # Linux
flutter build macos --release      # macOS
flutter build web --release        # Web
```

## 🛠️ 技术栈

- [Flutter](https://flutter.dev) - UI 框架
- [Dart](https://dart.dev) - 编程语言
- [window_manager](https://pub.dev/packages/window_manager) - 窗口管理
- [file_selector](https://pub.dev/packages/file_selector) - 文件选择
- [flutter_markdown](https://pub.dev/packages/flutter_markdown) - Markdown 渲染
- [shared_preferences](https://pub.dev/packages/shared_preferences) - 本地存储
- [path_provider](https://pub.dev/packages/path_provider) - 历史版本本地存储目录

### 最新版本 v1.0.9

- 跨平台 Shader 真液态玻璃：新增 `GlassBackdropController` / `GlassBackdropScope` 捕获背景快照，在 Skia 后端用 `CustomPaint` + `FragmentShader` 直接绘制同一折射着色器，Windows/Linux/macOS 也能获得真实圆角 SDF 透镜折射、RGB 色散与菲涅尔高光，不再只回退模糊
- 背景层与内容层拆分：背景独立 `RepaintBoundary` 便于捕获快照；设置变化/窗口缩放/图片解码后自动重捕获并刷新折射
- 着色器统一支持两种采样模式：Impeller 走 `BackdropFilter` 实时背景采样，Skia 走背景快照映射采样；折射生效时降低染色不透明度，让折射效果更明显
- 轻量模式仍不加载着色器、不捕获背景、不启用模糊

### v1.0.8

- 真实液态玻璃：接入自定义 GLSL 着色器（`shaders/liquid_glass.frag`），通过 `BackdropFilter` + `ImageFilter.compose(shader, blur)` 在 GPU 上逐像素实时演算背景：圆角 SDF 边缘法线折射偏移、RGB 色散错位采样、菲涅尔边缘高光、边缘压暗与内沿提亮
- 运行时自动检测 `ImageFilter.isShaderFilterSupported`：Impeller 后端（Android/iOS 等）启用真实折射，Skia/Web 后端自动回退到原有模糊 + 高光玻璃；轻量模式仍为无模糊渐变、不加载着色器
- 着色器加载失败或滤镜创建失败自动降级，不影响编辑功能
- 视觉延续：渐变镜面描边、内圈倒角高光、径向高光、高光带、底部暗角与鼠标移入流光

### v1.0.7

- 液态玻璃视觉升级（默认仍关闭）：开启后新增渐变镜面描边、内圈倒角高光、左上径向高光、斜向高光带、底部厚度暗角与鼠标移入流光扫过；模糊半径提升至 18（按平台自适应），默认阴影加深
- 玻璃性能延续：非玻璃/轻量模式零额外开销；轻量模式下保留无模糊渐变与简化高光，流光与额外装饰关闭；静态高光层与流光层分别独立重绘
- 测试增强：新增液态玻璃鼠标悬停流光动画与收敛测试

### v1.0.6

- 自动保存：设置面板可开关与选择间隔（15 秒 / 30 秒 / 1 分钟 / 5 分钟），文件菜单可快速开关；定时静默保存已打开文件，关闭/切换文件前自动落盘；未命名文档与 Web 端自动记录历史快照
- 历史修改：按文档最多保留 40 个版本，相同内容自动去重；支持列表预览（时间/大小/摘要）、查看全文、一键恢复、删除单条与清空历史；保存、自动保存、打开文件时自动记录，恢复前自动备份当前内容
- 历史存储：桌面/移动端保存于应用支持目录 `history` 子目录（按文档哈希分目录的原始文本文件，列表仅读取元数据与首 360 字节预览，完整内容按需读取），单快照上限 5MB；Web 端使用会话内存快照
- 动画流畅度：改用对称缓入缓出曲线（Cubic(0.4, 0, 0.2, 1)）与更从容的 150/220ms 时长，消除前段突跳；阴影与动画装饰拆分避免重绘模糊阴影；大文件自动保存/手动保存编码与历史快照哈希移出主线程
- 体验增强：文件菜单、侧边栏新增历史入口与自动保存开关，快捷键 `Ctrl/Cmd + Shift + H` 打开历史修改
- 延续 v1.0.5 优化：轻量模式、液态玻璃按需分组模糊与滤镜缓存、设置写入合并与按需主题重建、Web 照片背景安全回退、Android R8 + 按 ABI 拆包
- 测试增强：新增自动保存设置与间隔钳制、历史快照增删去重与 40 条裁剪、历史对话框恢复流程用例

## 📸 截图

<p align="center">
  <img src="screenshots/screenshot1.png" width="80%" alt="主界面">
</p>

## 🤝 贡献

欢迎提交 Issue 和 Pull Request！

1. Fork 本仓库
2. 创建你的特性分支 (`git checkout -b feature/AmazingFeature`)
3. 提交你的修改 (`git commit -m 'Add some AmazingFeature'`)
4. 推送到分支 (`git push origin feature/AmazingFeature`)
5. 打开一个 Pull Request

## 📄 许可证

本项目采用 [MIT](LICENSE) 许可证开源。

## 👨‍💻 开发者

**linfon18** @ Loft Games

- GitHub: [@linfon18](https://github.com/linfon18)

---

<p align="center">
  <sub>仅 Flutter 初学入手尝试，不保证更新</sub>
</p>
