-- ============================================================================
-- WezTerm 配置（开箱即用）
--
-- 由 dotfiles 仓库管理，install.sh --wezterm 会把本文件软链到：
--   ~/.config/wezterm/wezterm.lua
--
-- 设计取向：与 ghostty.config 保持一致（字体、内边距、光标、行为），
-- 界面用「无边框 + 集成窗口按钮 + fancy tab bar」做现代化。
-- 仅使用稳定版可用的配置项（nightly-only 的选项一律不用）。
-- ============================================================================

local wezterm = require 'wezterm'

local config = wezterm.config_builder()

local is_mac = wezterm.target_triple:find('darwin') ~= nil
local is_win = wezterm.target_triple:find('windows') ~= nil

-- 修饰键：
--   标签页 - macOS 用 Command，其他平台用 CTRL+SHIFT（与 wezterm 默认一致）
--   窗格   - macOS 对齐 Ghostty；其他平台保留 ALT 组合
local tab_mod = is_mac and 'SUPER' or 'CTRL|SHIFT'
local pane_mod = 'ALT'
local split_mod = is_mac and 'SUPER' or pane_mod
local pane_nav_mod = is_mac and 'SUPER|ALT' or pane_mod

-- Catppuccin Mocha 调色板（用于窗口框架、标签栏与光标等细节）
local palette = {
  base = '#1e1e2e',
  mantle = '#181825',
  crust = '#11111b',
  surface0 = '#313244',
  surface1 = '#45475a',
  surface2 = '#585b70',
  overlay0 = '#6c7086',
  subtext1 = '#bac2de',
  text = '#cdd6f4',
  mauve = '#cba6f7',
  peach = '#fab387',
}

-- Termius 风格标签栏配色：深色底 + 药丸形标签 + 蓝色高亮
local termius = {
  bar = '#151b2b',
  tab = '#1e273b',
  tab_hover = '#28334d',
  active = '#32405e',
  fg = '#8b96ad',
  fg_active = '#e7edf7',
  accent = '#5b9cff',
}
local ROUND_LEFT = '\u{e0b6}'
local ROUND_RIGHT = '\u{e0b4}'

-- ====================
-- 配色
-- ====================

-- Catppuccin Mocha 是 wezterm 内置主题，无需额外下载。
config.color_scheme = 'Catppuccin Mocha'

-- color_scheme 之上再覆盖少量细节色（20220903 起 colors 会覆盖 scheme）
config.colors = {
  cursor_bg = palette.text,
  cursor_border = palette.peach,
  cursor_fg = palette.base,
  selection_bg = palette.surface2,
  selection_fg = palette.text,
  compose_cursor = palette.peach,
  visual_bell = palette.surface1,
  split = palette.surface0,
  scrollbar_thumb = palette.surface1,
  tab_bar = {
    background = termius.bar,
    inactive_tab_edge = termius.bar,
    active_tab = { bg_color = termius.active, fg_color = termius.fg_active, intensity = 'Bold' },
    inactive_tab = { bg_color = termius.tab, fg_color = termius.fg },
    inactive_tab_hover = { bg_color = termius.tab_hover, fg_color = termius.fg_active },
    new_tab = { bg_color = termius.tab, fg_color = termius.fg },
    new_tab_hover = { bg_color = termius.tab_hover, fg_color = termius.fg_active },
  },
}

-- ====================
-- 窗口与界面
-- ====================

-- 无边框：去掉系统标题栏，但保留可调整大小的边框（去掉 RESIZE 会导致无法缩放/最小化）
config.window_decorations = 'INTEGRATED_BUTTONS|RESIZE'
-- 集成窗口按钮：macOS 用原生红绿灯，其他平台画 Windows 风格按钮
config.integrated_title_button_style = is_mac and 'MacOsNative' or 'Windows'
config.integrated_title_button_color = 'Auto'
config.integrated_title_buttons = { 'Hide', 'Maximize', 'Close' }

-- macOS 红绿灯集成在标签栏中：即使只有一个标签也保留按钮区域，
-- 避免隐藏标签栏后原生按钮覆盖终端首行；其他平台仍自动隐藏单标签栏。
config.use_fancy_tab_bar = true
config.hide_tab_bar_if_only_one_tab = not is_mac
config.tab_bar_at_bottom = false
config.show_new_tab_button_in_tab_bar = true
config.show_tab_index_in_tab_bar = false
config.tab_max_width = 32

-- 圆角端由 format-tab-title 事件绘制（见文件末尾）；
-- 本机 20240203 使用 config.tab_bar_style.active_tab_left 会导致配置静默回退，故不用它。

-- 标签栏 / 窗口框架配色跟随 Termius 标签栏，避免红绿灯区域和 tab 底色割裂
config.window_frame = {
  font = wezterm.font { family = 'Roboto', weight = 'Medium' },
  -- fancy tab bar 高度 ≈ 标题字体 cell height × 1.75（无独立高度选项）。
  -- 16 接近 Termius 的视觉高度；Medium 避免字号变大后过于粗重。正文仍是 15。
  font_size = 16.0,
  active_titlebar_bg = termius.bar,
  inactive_titlebar_bg = termius.bar,
  active_titlebar_fg = termius.fg_active,
  inactive_titlebar_fg = termius.fg,
  active_titlebar_border_bottom = termius.bar,
  inactive_titlebar_border_bottom = termius.bar,
  button_fg = termius.fg,
  button_bg = termius.bar,
  button_hover_fg = termius.fg_active,
  button_hover_bg = termius.tab_hover,
}

-- 纯色背景，不启用背景图 / 模糊（wezterm 不支持 ghostty 的自定义 shader）
config.window_background_opacity = 1.0
config.window_padding = {
  left = '20px',
  right = '20px',
  top = '10px',
  bottom = '10px',
}
config.enable_scroll_bar = false
config.initial_cols = 120
config.initial_rows = 32

-- 关闭窗口 / 标签 / 分屏不再弹出确认（本机版本只支持 AlwaysPrompt / NeverPrompt）
config.window_close_confirmation = 'NeverPrompt'

-- ====================
-- 字体与文本渲染
-- ====================

-- 与 ghostty 保持一致：Maple Mono NF CN 单字体已覆盖拉丁 + 中文 + Nerd Font 图标
-- （CJK 严格 2:1 对齐），只额外保留 emoji 回退。
config.font = wezterm.font_with_fallback {
  { family = 'Maple Mono NF CN', weight = 'Medium' },
  'Apple Color Emoji',
  'Noto Color Emoji',
}
config.font_size = 15.0
config.line_height = 1.0
-- 关闭连字（对应 ghostty 的 font-feature = -calt）
config.harfbuzz_features = { 'calt=0', 'clig=0', 'liga=0' }

-- ====================
-- 光标
-- ====================
--
-- ghostty 用 cursor_blaze.glsl 做光标动效，wezterm 不支持自定义 shader，
-- 这里用「实心方块 + 恒定速率闪烁」替代。
config.default_cursor_style = 'BlinkingBlock'
config.cursor_blink_rate = 600
config.cursor_blink_ease_in = 'Constant'
config.cursor_blink_ease_out = 'Constant'

-- ====================
-- 行为
-- ====================

-- shell 正常退出时关闭对应 pane（只影响 pane，不影响 wezterm 进程生命周期）
config.exit_behavior = 'Close'
-- 关闭最后一个窗口后 GUI 进程退出；pane 和里面的进程由独立的 wezterm-mux-server 保留
-- （见下方 unix_domains）。这样再打开 WezTerm 才会走 default_gui_startup_args = { 'connect', 'unix' }，
-- 接回原来的标签/分屏，而不是在旧 GUI 实例里新建一个 tab。
config.quit_when_all_windows_are_closed = true
-- 与 tmux.conf 的 history-limit 保持一致
config.scrollback_lines = 50000
config.audible_bell = 'Disabled'
-- 无声提示：收到 BEL 时让背景轻微闪一下（wezterm 没有 ghostty 的铃声动画）
config.visual_bell = {
  fade_in_duration_ms = 60,
  fade_out_duration_ms = 120,
  fade_in_function = 'EaseOut',
  fade_out_function = 'EaseIn',
  target = 'BackgroundColor',
}
config.hide_mouse_cursor_when_typing = true
-- 输入时把滚轮交给应用（vim/tmux 等），而不是切换标签
config.mouse_wheel_scrolls_tabs = false
config.alternate_buffer_wheel_scroll_speed = 3
-- 自动重载配置 + 检查更新（对应 ghostty auto-update = check）
config.automatically_reload_config = true
config.check_for_updates = true
-- 现代 TUI 应用需要的 kitty 键盘协议
config.enable_kitty_keyboard = true
-- 帧率匹配显示器刷新率（避免 120fps 渲染到 60Hz 外接屏时闪烁）
config.max_fps = 60
config.animation_fps = 60

-- 右键复制当前选区到系统剪贴板（无选区时无副作用）。
-- 应用启用鼠标报告（tmux/vim 等）时事件仍交给应用；按住 Shift 可绕过报告并触发此绑定。
config.mouse_bindings = {
  {
    event = { Down = { streak = 1, button = 'Right' } },
    mods = 'NONE',
    action = wezterm.action.CopyTo 'Clipboard',
  },
}

-- 持久 mux：把 tab / pane 放进独立的 wezterm-mux-server，而不是随 GUI 进程生死的 local domain。
-- 关闭窗口只是 detach；重开（wezterm connect unix，或正常启动 WezTerm）会恢复原有布局与进程。
-- 注意：default_gui_startup_args 只在启动时读取，改完需重启 wezterm 才生效。
config.unix_domains = {
  { name = 'unix' },
}
config.default_gui_startup_args = { 'connect', 'unix' }

-- macOS 默认 OpenGL 在 Apple Silicon + 外接 5K 屏上会整窗闪烁
-- （wezterm#7428 / #6863），改用 WebGpu（Metal）。其他平台保留默认。
if is_mac then
  config.front_end = 'WebGpu'
end

-- macOS：Option 键作为 Alt 发送转义序列（对应 ghostty macos-option-as-alt = true）
if is_mac then
  config.send_composed_key_when_left_alt_is_pressed = false
  config.send_composed_key_when_right_alt_is_pressed = true
end

-- ====================
-- 快捷键
-- ====================
--
-- 标签页：Cmd（macOS）/ CTRL+SHIFT（Linux、Windows）
-- 窗格：  macOS 与 Ghostty 默认分屏 / 导航 / 缩放一致，其他平台用 ALT
config.keys = {
  -- 切换标签（对应 ghostty super+left/right）
  { key = 'LeftArrow', mods = tab_mod, action = wezterm.action.ActivateTabRelative(-1) },
  { key = 'RightArrow', mods = tab_mod, action = wezterm.action.ActivateTabRelative(1) },
  -- 新建 / 关闭标签
  { key = 't', mods = tab_mod, action = wezterm.action.SpawnTab 'CurrentPaneDomain' },
  -- 关闭：只关当前分屏；退到最后一个分屏时关标签，最后一个标签时关窗口
  -- （对齐 ghostty 的 super+w = close_surface；不弹确认）
  { key = 'w', mods = tab_mod, action = wezterm.action.CloseCurrentPane { confirm = false } },
  -- macOS：Cmd+D 向右分屏，Cmd+Shift+D 向下分屏（与 Ghostty 一致）
  { key = is_mac and 'd' or '\\', mods = split_mod, action = wezterm.action.SplitHorizontal { domain = 'CurrentPaneDomain' } },
  { key = is_mac and 'd' or '-', mods = is_mac and 'SUPER|SHIFT' or pane_mod, action = wezterm.action.SplitVertical { domain = 'CurrentPaneDomain' } },
  -- macOS：Cmd+Option+方向键；其他平台：Alt+h/j/k/l
  { key = is_mac and 'LeftArrow' or 'h', mods = pane_nav_mod, action = wezterm.action.ActivatePaneDirection 'Left' },
  { key = is_mac and 'DownArrow' or 'j', mods = pane_nav_mod, action = wezterm.action.ActivatePaneDirection 'Down' },
  { key = is_mac and 'UpArrow' or 'k', mods = pane_nav_mod, action = wezterm.action.ActivatePaneDirection 'Up' },
  { key = is_mac and 'RightArrow' or 'l', mods = pane_nav_mod, action = wezterm.action.ActivatePaneDirection 'Right' },
  -- macOS：Opt+← / Opt+→ = 按单词跳跃。
  -- Option 已作为 Meta（上面的 send_composed_key_when_left_alt_is_pressed = false），
  -- 但 wezterm 默认把 Alt+方向键编码成 CSI 1;3D / 1;3C，zsh / bash 默认不认，
  -- 因此显式发送 readline / emacs 的 ESC b、ESC f（与 Terminal.app、iTerm 的 Meta 行为一致）。
  { key = 'LeftArrow', mods = 'ALT', action = wezterm.action.SendString '\x1bb' },
  { key = 'RightArrow', mods = 'ALT', action = wezterm.action.SendString '\x1bf' },
  -- 窗格最大化 / 还原：macOS 对应 Ghostty 的 Cmd+Shift+Enter
  { key = is_mac and 'Enter' or 'z', mods = is_mac and 'SUPER|SHIFT' or pane_mod, action = wezterm.action.TogglePaneZoomState },
  -- 显式复制：有选区时复制到系统剪贴板，避免只依赖“选中即自动复制”。
  -- macOS 用 Cmd+C（默认绑定，这里显式声明）；其他平台用 Ctrl+Shift+C。
  { key = 'c', mods = 'SUPER', action = wezterm.action.CopyTo 'Clipboard' },
  { key = 'c', mods = 'CTRL|SHIFT', action = wezterm.action.CopyTo 'Clipboard' },
  -- 重载配置
  { key = 'r', mods = tab_mod, action = wezterm.action.ReloadConfiguration },
  -- 命令面板（可搜索全部动作与快捷键）
  { key = 'p', mods = tab_mod, action = wezterm.action.ActivateCommandPalette },
  -- 搜索
  { key = 'f', mods = tab_mod, action = wezterm.action.Search { CaseSensitiveString = '' } },
  -- 全屏
  { key = 'Enter', mods = tab_mod, action = wezterm.action.ToggleFullScreen },
}
-- 字号调整（Cmd/Ctrl +/-/0）沿用 wezterm 默认绑定，无需重复声明。

-- ====================
-- 可选：Windows / WSL 相关（按需取消注释）
-- ====================
--
-- 默认打开 WSL 发行版（名称用 `wsl -l -v` 查看）：
-- if is_win then
--   config.default_domain = 'WSL:Ubuntu'
-- end
--
-- 追加 SSH 域，便于 `Ctrl+Shift+P` 命令面板里直接连服务器：
-- config.ssh_domains = {
--   { name = 'devbox', remote_address = 'devbox.example.com', username = 'root' },
-- }

-- ====================
-- Termius 风格 tab 标题：左侧图标 + 亮色激活态 + hover 反馈
-- ====================
local function basename(path)
  return (path:gsub('.*[/\\]', ''))
end

local function tab_icon(tab)
  local name = basename(tab.active_pane.foreground_process_name or '')
  if name == 'ssh' then
    return wezterm.nerdfonts.md_ssh
  elseif name == 'nvim' or name == 'vim' then
    return wezterm.nerdfonts.fa_code
  end
  return wezterm.nerdfonts.md_console
end

wezterm.on('format-tab-title', function(tab, tabs, panes, cfg, hover, max_width)
  local bg, fg, icon_fg = termius.tab, termius.fg, termius.fg
  if tab.is_active then
    bg, fg, icon_fg = termius.active, termius.fg_active, termius.accent
  elseif hover then
    bg, fg, icon_fg = termius.tab_hover, termius.fg_active, termius.accent
  end

  local title = tab.tab_title
  if not title or #title == 0 then
    title = tab.active_pane.title
  end
  title = wezterm.truncate_right(title, math.max(0, max_width - 5))

  return {
    -- 左圆角：前景色用 tab 底色，背景色用 bar 底色，形成药丸左端
    { Background = { Color = termius.bar } },
    { Foreground = { Color = bg } },
    { Text = ROUND_LEFT },
    { Background = { Color = bg } },
    { Foreground = { Color = icon_fg } },
    { Text = ' ' .. tab_icon(tab) .. ' ' },
    { Foreground = { Color = fg } },
    { Attribute = { Intensity = tab.is_active and 'Bold' or 'Normal' } },
    { Text = title .. ' ' },
    -- 右圆角
    { Background = { Color = termius.bar } },
    { Foreground = { Color = bg } },
    { Text = ROUND_RIGHT },
  }
end)

return config
