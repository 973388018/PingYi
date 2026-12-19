import Foundation

enum Lexicon {
    static func key(_ text: String) -> String {
        text.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static let builtin: [String: String] = {
        var entries = [String: String]()
        for item in data.split(whereSeparator: { $0 == "|" || $0 == "\n" }) {
            let parts = item.split(separator: "=", maxSplits: 1)
            if parts.count == 2 { entries[key(String(parts[0]))] = String(parts[1]) }
        }
        return entries
    }()

    static func match(_ text: String, custom: [String:String], domain: [String:String] = [:], fallback:[String:String] = [:]) -> String? {
        func lookup(_ word: String) -> String? {
            let k = key(word)
            return custom[k] ?? domain[k] ?? fallback[k] ?? builtin[k]
        }
        if let exact = lookup(text) { return exact }
        var label = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var trailing = ""
        // Preserve keyboard equivalents and punctuation on menu commands.
        if let index = label.firstIndex(where: { "⌘⌥⌃⇧".contains($0) }), index > label.startIndex {
            trailing = " " + String(label[index...])
            label = String(label[..<index]).trimmingCharacters(in: .whitespaces)
        }
        for (suffix, replacement) in [("...", "…"), ("…", "…"), (":", "："), ("?", "？"), (".", "。")] where label.hasSuffix(suffix) {
            label.removeLast(suffix.count)
            trailing = replacement + trailing
            break
        }
        if let result = lookup(label) { return result + trailing }
        // Vision can group neighbouring menu items into one observation.
        let words = label.split(whereSeparator: { $0.isWhitespace })
        guard (2...18).contains(words.count) else { return nil }
        var result = [String]()
        var start = 0
        while start < words.count {
            var end = min(start+5, words.count)
            while end > start && lookup(words[start..<end].joined(separator:" ")) == nil { end -= 1 }
            guard end > start, let translation = lookup(words[start..<end].joined(separator:" ")) else { return nil }
            result.append(translation)
            start = end
        }
        return result.joined(separator:"  ") + trailing
    }

    private static let data = """
File=文件|Edit=编辑|View=显示|Go=前往|Window=窗口|Help=帮助|Tools=工具|Format=格式|History=历史记录|Bookmarks=书签|Favorites=个人收藏|Develop=开发|Extensions=扩展|Services=服务|About=关于|Preferences=偏好设置|Settings=设置|System Settings=系统设置|System Preferences=系统偏好设置|Quick Settings=快速设置|Hide=隐藏|Hide Others=隐藏其他应用|Show All=全部显示|Quit=退出|Force Quit=强制退出
New=新建|New File=新建文件|New Folder=新建文件夹|New Window=新建窗口|New Tab=新建标签页|New Document=新建文稿|New Project=新建项目|New Private Window=新建无痕窗口|New from Clipboard=从剪贴板新建|Open=打开|Open File=打开文件|Open Folder=打开文件夹|Open With=打开方式|Open Recent=打开最近使用的项目|Recent Files=最近使用的文件|Recent Projects=最近使用的项目|Open Project=打开项目|Reopen Closed Tab=重新打开关闭的标签页|Close=关闭|Close Window=关闭窗口|Close Tab=关闭标签页|Close All=全部关闭|Save=保存|Save As=另存为|Save All=全部保存|Save Changes=保存更改|Save a Copy=保存副本|Don't Save=不保存|Don’t Save=不保存|Discard=放弃|Discard Changes=放弃更改|Revert=恢复|Revert To=复原到|Duplicate=创建副本|Rename=重命名|Move=移动|Move To=移动到|Move to Trash=移到废纸篓|Export=导出|Export As=导出为|Export Settings=导出设置|Import=导入|Import File=导入文件|Share=共享|Print=打印|Page Setup=页面设置|Print Preview=打印预览|Properties=属性|Get Info=显示简介|Show in Finder=在访达中显示|Reveal in Finder=在访达中显示|Compress=压缩|Extract=解压|Browse=浏览|Browse Files=浏览文件
Undo=撤销|Redo=重做|Cut=剪切|Copy=拷贝|Copy Link=复制链接|Copy Path=复制路径|Copy Text=复制文本|Paste=粘贴|Paste and Match Style=粘贴并匹配样式|Delete=删除|Delete All=全部删除|Remove=移除|Remove All=全部移除|Clear=清除|Clear All=全部清除|Clear History=清除历史记录|Clear Menu=清除菜单|Select All=全选|Select None=取消全选|Deselect All=取消全选|Find=查找|Search=搜索|Search Settings=搜索设置|Search Results=搜索结果|Find Next=查找下一个|Find Previous=查找上一个|Replace=替换|Replace All=全部替换|Find and Replace=查找和替换|Spelling and Grammar=拼写和语法|Substitutions=替换|Transformations=转换|Speech=语音|Start Dictation=开始听写|Emoji & Symbols=表情与符号|Clipboard=剪贴板|Select=选择|Selection=所选内容|Select File=选择文件|Select Folder=选择文件夹
Zoom=缩放|Zoom In=放大|Zoom Out=缩小|Actual Size=实际大小|Fit to Window=适合窗口|Full Screen=全屏|Enter Full Screen=进入全屏幕|Exit Full Screen=退出全屏幕|Minimize=最小化|Maximize=最大化|Bring All to Front=前置全部窗口|Merge All Windows=合并所有窗口|Show Sidebar=显示边栏|Hide Sidebar=隐藏边栏|Toggle Sidebar=切换边栏|Show Toolbar=显示工具栏|Hide Toolbar=隐藏工具栏|Customize Toolbar=自定义工具栏|Show Status Bar=显示状态栏|Hide Status Bar=隐藏状态栏|Show Tab Bar=显示标签栏|Hide Tab Bar=隐藏标签栏|Show All Tabs=显示所有标签页|Always on Top=始终置顶|Appearance=外观|Layout=布局|Display=显示|Displays=显示器|Screen=屏幕|Sidebar=边栏|Toolbar=工具栏|Status Bar=状态栏|Menu Bar=菜单栏|Navigation=导航|Panels=面板|Panel=面板|Inspector=检查器|Split View=分屏视图|Grid=网格|List=列表|Sort=排序|Sort By=排序方式|Group By=分组方式|Filter=筛选|Filters=筛选条件|Ascending=升序|Descending=降序|Preview=预览|Refresh=刷新|Reload=重新载入|Reload Page=重新载入页面|Back=返回|Go Back=返回|Forward=前进|Home=主页|Start Page=起始页|Address=地址|Location=位置|Next Tab=下一个标签页|Previous Tab=上一个标签页
OK=好|Yes=是|No=否|Cancel=取消|Confirm=确认|Continue=继续|Continue Anyway=仍要继续|Next=下一步|Previous=上一步|Finish=完成|Done=完成|Apply=应用|Apply Changes=应用更改|Accept=接受|Decline=拒绝|Agree=同意|Disagree=不同意|Allow=允许|Allow Access=允许访问|Always Allow=始终允许|Deny=拒绝|Don't Allow=不允许|Don’t Allow=不允许|Later=稍后|Not Now=暂不|Skip=跳过|Skip for Now=暂时跳过|Try Again=再试一次|Retry=重试|Learn More=了解更多|Read More=阅读更多|Show More=显示更多|Show Less=收起|View All=查看全部|See All=查看全部|More=更多|More Options=更多选项|Details=详细信息|Show Details=显示详细信息|Hide Details=隐藏详细信息|Got It=知道了|Dismiss=关闭|Ignore=忽略|Report=报告|Report a Problem=报告问题|Send Feedback=发送反馈|Feedback=反馈|Reset=重置|Reset All=全部重置|Restore=恢复|Restore Defaults=恢复默认设置|Reset to Defaults=还原默认设置|Default=默认|Defaults=默认值|Recommended=推荐|Optional=可选|Required=必填|Enable=启用|Disable=停用|Enabled=已启用|Disabled=已停用|On=开|Off=关|Always=始终|Never=从不|Ask=询问|Auto=自动|Automatic=自动|Manual=手动|All=全部|None=无|Other=其他|Custom=自定义|Customize=自定义|Change=更改|Change Settings=更改设置|Manage=管理|Manage Storage=管理储存空间|Choose=选取|Choose File=选取文件|Choose Folder=选取文件夹|Choose a File=选取文件|Create=创建|Create New=新建|Add=添加|Add Folder=添加文件夹|Update=更新|Check for Updates=检查更新|Check for Updates Automatically=自动检查更新|Automatically Check for Updates=自动检查更新|Install=安装|Install Now=立即安装|Uninstall=卸载|Update Now=立即更新|Restart=重新启动|Restart Now=立即重启|Restart Later=稍后重启|Shut Down=关机|Sleep=睡眠|Lock Screen=锁定屏幕
General=通用|General Settings=通用设置|Advanced=高级|Advanced Settings=高级设置|Basic=基础|Basic Settings=基础设置|Options=选项|Configuration=配置|Language=语言|Languages=语言|Language & Region=语言与地区|System Language=系统语言|Region=地区|Date & Time=日期与时间|Time Zone=时区|English=英语|Chinese=中文|Simplified Chinese=简体中文|Japanese=日语|Theme=主题|Color Theme=颜色主题|Dark Mode=深色模式|Light Mode=浅色模式|Light=浅色|Dark=深色|System=系统|System Default=系统默认|Use System Settings=使用系统设置|Follow System=跟随系统|Accent Color=强调色|Background=背景|Background Color=背景颜色|Wallpaper=墙纸|Brightness=亮度|Resolution=分辨率|Scaling=缩放|Scale=比例|Accessibility=辅助功能|Keyboard=键盘|Keyboard Shortcuts=键盘快捷键|Shortcuts=快捷键|Shortcut=快捷键|Mouse=鼠标|Trackpad=触控板|Sound=声音|Volume=音量|Input=输入|Output=输出|Notifications=通知|Notification Center=通知中心|Enable Notifications=启用通知|Show Notifications=显示通知|Allow Notifications=允许通知|Do Not Disturb=勿扰模式|Focus=专注模式|Startup=启动|Launch at Login=登录时启动|Start at Login=登录时启动|Open at Login=登录时打开|Show in Menu Bar=在菜单栏中显示|Show in Dock=在程序坞中显示|Software Update=软件更新|Updates=更新|Version=版本|What's New=新功能|What’s New=新功能|Storage=储存空间|Memory=内存|Performance=性能|Energy=能耗|Battery=电池|Power=电源
Security=安全性|Privacy=隐私|Privacy & Security=隐私与安全性|Security & Privacy=安全性与隐私|Permissions=权限|Screen Recording=屏幕录制|Screen & System Audio Recording=屏幕与系统录音|Open Settings=打开设置|Open System Settings=打开系统设置|Microphone=麦克风|Camera=相机|Photos=照片|Contacts=通讯录|Calendar=日历|Reminders=提醒事项|Files and Folders=文件与文件夹|Full Disk Access=完全磁盘访问权限|Network=网络|Network Settings=网络设置|Bluetooth=蓝牙|Wi-Fi=无线局域网|Connected=已连接|Disconnected=已断开|Connecting=正在连接|Online=在线|Offline=离线|Connect=连接|Disconnect=断开连接|Connection=连接|Server=服务器|Port=端口|Proxy=代理|Sync=同步|Sync Now=立即同步|Backup=备份|Back Up Now=立即备份|Cloud=云端|Local=本地|Devices=设备|Device=设备|Shared=共享|Sharing=共享|Private=私有|Public=公开
Account=账户|Accounts=账户|Account Settings=账户设置|Profile=个人资料|Edit Profile=编辑个人资料|Personal=个人|Name=名称|Full Name=全名|First Name=名|Last Name=姓|User=用户|Users=用户|Username=用户名|User Name=用户名|Email=邮箱|Email Address=电子邮件地址|Email or Username=邮箱或用户名|Password=密码|Confirm Password=确认密码|Change Password=更改密码|Forgot Password=忘记密码|Remember Me=记住我|Sign In=登录|Sign Out=退出登录|Log In=登录|Log Out=退出登录|Login=登录|Logout=退出登录|Sign Up=注册|Register=注册|Create Account=创建账户|Create an Account=创建账户|Welcome=欢迎|Welcome Back=欢迎回来|Get Started=开始使用|Getting Started=入门指南|Quick Start=快速开始|Subscription=订阅|Plan=方案|Free=免费|Upgrade=升级|Upgrade Now=立即升级|Buy Now=立即购买|Start Free Trial=开始免费试用|Restore Purchases=恢复购买|Billing=账单|Payment=付款|License=许可证|Activate=激活|Terms of Service=服务条款|Privacy Policy=隐私政策|Support=支持|Help Center=帮助中心|Documentation=文档|User Guide=使用指南|Tutorials=教程|Contact Us=联系我们|FAQ=常见问题
Desktop=桌面|Documents=文稿|Downloads=下载项目|Applications=应用程序|Apps=应用|Utilities=实用工具|Music=音乐|Movies=影片|Pictures=图片|Library=资源库|Recents=最近使用|Recent=最近|Today=今天|Yesterday=昨天|Tomorrow=明天|This Week=本周|Last Week=上周|Tags=标签|Trash=废纸篓|Empty Trash=清倒废纸篓|Folder=文件夹|Folders=文件夹|Files=文件|File Name=文件名|Filename=文件名|File Type=文件类型|File Size=文件大小|Kind=种类|Date=日期|Date Modified=修改日期|Date Created=创建日期|Modified=已修改|Created=创建时间|Author=作者|Title=标题|Description=描述|Type=类型|Path=路径|Size=大小|Small=小|Medium=中|Large=大|Original=原始|Source=来源|Destination=目标位置|Save to=保存到|Save As Default=设为默认|Where=位置|Download=下载|Upload=上传|Downloading=正在下载|Uploading=正在上传|Loading=正在载入|Processing=正在处理|Completed=已完成|Ready=就绪|Failed=失败|Status=状态|Success=成功|Warning=警告|Error=错误|Information=信息|No Results=无结果|No Results Found=未找到结果|No Items=无项目|No Selection=未选择|Are you sure=确定要继续吗|Something went wrong=出现问题|Please try again=请重试|Please wait=请稍候|All changes saved=已保存所有更改|Changes saved=更改已保存|You have unsaved changes=有未保存的更改|Do you want to save your changes=要保存更改吗|This action cannot be undone=此操作无法撤销
Start=开始|Stop=停止|Pause=暂停|Resume=继续|Run=运行|Build=构建|Debug=调试|Test=测试|Product=产品|Project=项目|Projects=项目|Workspace=工作区|Workspaces=工作区|Dashboard=概览|Explorer=资源管理器|Editor=编辑器|Code=代码|Terminal=终端|New Terminal=新建终端|Console=控制台|Logs=日志|Log=日志|Output Directory=输出目录|Source Control=源代码管理|Repository=仓库|Branch=分支|Commit=提交|Changes=更改|Pull=拉取|Push=推送|Merge=合并|Compare=比较|Dependencies=依赖项|Package=软件包|Plugins=插件|Plugin=插件|Templates=模板|Template=模板|Resources=资源|Assets=资源|Environment=环境|Developer=开发者|Developer Tools=开发者工具|Command Palette=命令面板|Run and Debug=运行与调试|Problems=问题|Warnings=警告|Errors=错误|Line Numbers=行号|Word Wrap=自动换行|Auto Save=自动保存|Autosave=自动保存|New Chat=新对话|Chat=聊天|Messages=消息|Message=消息|Send=发送|Reply=回复|New Message=新消息|Inbox=收件箱|Sent=已发送|Drafts=草稿|Archive=归档|Unread=未读|Mark as Read=标为已读|Notes=备忘录|Tasks=任务|Team=团队|Members=成员|Invite=邀请|Collaborate=协作|Comments=评论|Comment=评论|Publish=发布|Link=链接|Open Link=打开链接|Open in Browser=在浏览器中打开|More Info=更多信息
Text=文本|Font=字体|Fonts=字体|Font Size=字号|Font Family=字体系列|Style=样式|Styles=样式|Regular=常规|Bold=粗体|Italic=斜体|Underline=下划线|Alignment=对齐方式|Align Left=左对齐|Align Right=右对齐|Center=居中|Left=左|Right=右|Top=顶部|Bottom=底部|Spacing=间距|Line Spacing=行间距|Paragraph=段落|Insert=插入|Table=表格|Page=页面|Pages=页面|Document=文稿|Design=设计|Layer=图层|Layers=图层|New Layer=新建图层|Object=对象|Arrange=排列|Group=编组|Ungroup=取消编组|Lock=锁定|Unlock=解锁|Visible=可见|Hidden=隐藏|Show=显示|Transform=变换|Rotate=旋转|Flip=翻转|Crop=裁剪|Resize=调整大小|Image=图像|Images=图像|Image Size=图像大小|Canvas=画布|Canvas Size=画布大小|Width=宽度|Height=高度|Dimensions=尺寸|Pixels=像素|Quality=质量|High=高|Low=低|Best=最佳|Normal=正常|Color=颜色|Colors=颜色|Fill=填充|Stroke=描边|Border=边框|Shadow=阴影|Opacity=不透明度|Transparency=透明度|Transparent=透明|Contrast=对比度|Adjustments=调整|Effects=效果|Animation=动画|Mode=模式|Video=视频|Audio=音频|Media=媒体|Play=播放|Playback=播放|Record=录制|Recording=正在录制|Mute=静音|Unmute=取消静音|Speed=速度|Duration=时长|Timeline=时间轴|Track=轨道|Frame=帧|Frame Rate=帧率|Subtitles=字幕|Captions=字幕|Translate=翻译|Translation=翻译|Scan=扫描|Capture=截取|Screenshot=截屏|Screen Capture=屏幕捕捉|Original Text=原文|Translated Text=译文
ファイル=文件|編集=编辑|表示=显示|ウインドウ=窗口|ヘルプ=帮助|設定=设置|環境設定=偏好设置|キャンセル=取消|保存=保存|開く=打开|閉じる=关闭|終了=退出|検索=搜索|次へ=下一步|戻る=返回|ダウンロード=下载|確認=确认|削除=删除|파일=文件|편집=编辑|보기=显示|도움말=帮助|설정=设置|취소=取消|확인=确认|저장=保存|닫기=关闭|검색=搜索|Fichier=文件|Édition=编辑|Affichage=显示|Fenêtre=窗口|Aide=帮助|Annuler=取消|Enregistrer=保存|Ouvrir=打开|Datei=文件|Bearbeiten=编辑|Ansicht=显示|Fenster=窗口|Hilfe=帮助|Abbrechen=取消|Speichern=保存|Öffnen=打开|Archivo=文件|Editar=编辑|Ventana=窗口|Ayuda=帮助|Cancelar=取消|Guardar=保存|Abrir=打开
"""
}
