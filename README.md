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
- ⚡ **深度性能与内存优化** - 预览按需保留、高亮缓存自动释放、背景图缓存回收、超大高亮自动降级、大文件异步解码
- 🔄 **Markdown 分屏同步预览** - 编辑区与预览区双向同步滚动，输入实时刷新
- 📄 **全面 Markdown 解析** - GitHub Web 扩展集、任务列表、表格、脚注、删除线、Emoji、提示块、本地/网络/Data URI 图片
- 🔍 **查找与替换** - 支持大小写、全字匹配、替换当前与全部替换、快捷键 `Ctrl+F` / `Ctrl+H`
- 🎯 **转到行** - 快速跳转到指定行号并平滑滚动，`Ctrl+G`
- ⌨️ **完整快捷键** - 新建、打开、保存、撤销、重做、查找替换、跳转行、字体缩放、全屏、主题切换等
- 🎨 **自定义主题与流畅动画** - 主题切换过渡动画、按钮悬停微动效、加载与状态动画
- 🌓 **主题切换** - 深色/浅色/自动（跟随系统）三种模式
- 🖥️ **窗口增强** - 全屏（F11）、窗口置顶、最小化/最大化/关闭保存确认
- 🌐 **多编码读写** - UTF-8 / UTF-8 BOM / UTF-16 LE/BE / GBK / Latin-1 自动检测并保持编码保存，支持手动切换保存编码
- 🗂️ **更广文本范围** - 支持 60+ 编程/配置/文档扩展名，自动识别二进制文件并安全拦截
- 🪵 **日志高亮** - error/warn 关键字着色显示
- 📊 **JSON 工具** - 格式化、压缩、验证、Dart 类生成
- 🔷 **C# 语法高亮** - 完整的 C# 语法支持
- 📦 **大文件优化** - 异步流式解码避免界面卡顿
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
| `F5` | 重新加载当前文件 |
| `F11` | 切换全屏 |
| `Tab` / `Shift + Tab` | 缩进 / 取消缩进 |

## 📥 下载安装

### 最新版本

前往 [Releases](https://github.com/linfon18/FlutterNotePad/releases) 页面下载对应平台的安装包。

| 平台 | 下载 | 说明 |
|------|------|------|
| Windows | `FlutterNotePad-Windows-x64.zip` | 解压后运行 `notepad.exe` |
| Android | `app-release.apk` / `app-release.aab` | 安装 APK 或从应用商店下载 |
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
flutter build apk --release        # Android APK
flutter build appbundle --release  # Android AppBundle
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

### 最新版本 v1.0.2

- 内存优化：预览文本按需保留、高亮缓存退出释放、背景图缓存回收、超大文本自动降级
- 动画优化：主题切换过渡、侧边栏悬停缩放、加载/状态/计数动画
- Markdown 解析补全：GitHub Web 扩展、任务列表、表格、脚注、删除线、提示块、本地图片与图片缓存缩放
- 新增查找替换（Ctrl+H）、转到行（Ctrl+G）、全屏（F11）、窗口置顶
- 多编码读写：UTF-8 BOM / UTF-16 LE/BE / GBK / Latin-1 自动检测与按原编码保存
- 更广文本类型支持、二进制文件安全拦截、状态栏编码显示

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
