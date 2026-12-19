import Foundation

enum VocabularyMode:String, CaseIterable {
    case automatic = "自动匹配"
    case music = "音乐制作"
    case blender = "Blender"
    case general = "通用界面"

    static func application(name:String, identifier:String) -> Self {
        if identifier == "org.blenderfoundation.blender" { return .blender }
        let label = name.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
        let bundle = identifier.lowercased()
        if ["logic pro","logic","mainstage","garageband","live","fl studio","fabfilter","waves","izotope","waveshell","waves studio rack","reaper","pro tools",
            "cubase","nuendo","studio one","fender studio pro","bitwig studio","reason","digital performer",
            "maschine","maschine 2","luna","audacity","kontakt","serum","vital","melodyne",
            "omnisphere","waveform","ardour","soundtrack pro","dorico","sibelius","musescore","audition",
            "mixbus","mixcraft","audio hijack"].contains(label) { return .music }
        if ["ableton live","fl studio ","cubase ","nuendo ","studio one ","logic pro ","pro tools ",
            "maschine ","kontakt ","melodyne ","serum ","bitwig studio ","fabfilter ","waves ",
            "izotope ","adobe audition","steinberg ","guitar rig","komplete kontrol","amplitube",
            "audio unit hosting service","auhostingservice","vienna ensemble","soundtoys ","wave lab",
            "wavelab","reason ","superior drummer","ezdrummer","musescore ","dorico "].contains(where:label.hasPrefix) {
            return .music
        }
        if ["com.apple.logic","com.apple.garageband","com.apple.mainstage","com.apple.audio.auhosting",
            "com.ableton.live","com.image-line.flstudio","com.steinberg.cubase","com.steinberg.nuendo",
            "com.presonus.studioone","com.avid.protools","com.cockos.reaper","com.bitwig.studio",
            "com.native-instruments.","com.fabfilter.","com.wavesaudio.","com.xferrecords.serum",
            "com.izotope.","com.spectrasonics.","com.celemony.","com.arturia."].contains(where:bundle.hasPrefix) {
            return .music
        }
        return .general
    }

    // For an image or clipboard there is no window owner. Require corroborating
    // labels before treating ambiguous words such as "Send" as audio controls.
    static func infer(_ lines:[Fragment]) -> Self {
        var audio = Set<String>(), blender = Set<String>()
        for line in lines.prefix(400) {
            let k = Lexicon.key(line.text)
            if ["piano roll","piano roll editor","midi track","audio track","channel strip","audio fx",
                "mixconsole","drum rack","eq eight","audio effects","software instrument","vst instruments",
                "ableton live","logic pro","garageband","pro tools","fl studio","fabfilter pro-q 3",
                "fabfilter pro-q 4","serum","audio insert","midi effects","sidechain input"].contains(k) { return .music }
            if ["object mode","geometry nodes","pose mode","sculpt mode","viewport shading","scene collection"].contains(k) { return .blender }
            if ["attack","release","threshold","ratio","knee","makeup","makeup gain","decay","sustain",
                "oscillator","cutoff","resonance","compressor","reverb","delay","limiter","gain","pan",
                "mute","solo","send","sends","inserts","dry","wet","dry/wet","tempo","quantize"].contains(k) { audio.insert(k) }
            if ["mesh","vertex","vertices","faces","extrude","modifiers","outliner","sculpting"].contains(k) { blender.insert(k) }
        }
        if audio.count >= 3 { return .music }
        if blender.count >= 3 { return .blender }
        return .general
    }
}

struct TermEntry: Identifiable {
    let source:String
    let target:String
    let category:String
    let domain:VocabularyMode
    var id:String { domain.rawValue + "/" + source }

    static func parse(_ text:String,domain:VocabularyMode) -> [TermEntry] {
        var section = domain.rawValue
        var items = [TermEntry]()
        for line in text.split(whereSeparator:\.isNewline) {
            if line.hasPrefix("#") { section = String(line.dropFirst()); continue }
            for pair in line.split(separator:"|") {
                let parts = pair.split(separator:"=",maxSplits:1)
                if parts.count == 2 {
                    items.append(TermEntry(source:String(parts[0]),target:String(parts[1]),category:section,domain:domain))
                }
            }
        }
        return items
    }
}

enum MusicVocabulary {
    static let entries = TermEntry.parse(data,domain:.music)
    static let terms = Dictionary(entries.map { (Lexicon.key($0.source),$0.target) },uniquingKeysWith:{ a,_ in a })

    // Keep musical keys, time signatures, meter readings and units untouched.
    private static let parameter = try! NSRegularExpression(pattern:
        #"(?i)^(?:[A-G](?:[#♯b♭]?)(?:-?[0-9]|maj7?|min7?|m7?|dim7?|sus[24]|add9|aug|[79])?|[+−–\-±]?(?:∞|inf|\d+(?:[.,:|/]\d+)*)(?:\s?(?:dB(?:FS|TP|u)?|LUFS|LU|k?Hz|ms|s|sec|BPM|%|st|ct|cents?|semitones?|samples?|bits?|bars?|beats?|oct|x|×|°))?|dB(?:FS|TP)?|LUFS|LU|k?Hz|ms|BPM|MIDI|VST[23]?|AU|AAX|ASIO|ADSR|LFO|FFT|RMS|PCM|WAV|AIFF|MP3|FLAC|MPE|S/PDIF)$"#)
    static func isParameter(_ text:String) -> Bool {
        parameter.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)) != nil
    }

    static func removingIndicator(_ item:Fragment) -> Fragment {
        // Vision sometimes includes an LED or disclosure marker in the text box.
        guard let first = item.text.first, "•●◉◦▸▾▶▼".contains(first),
              item.text.dropFirst().first?.isWhitespace == true else { return item }
        let label = String(item.text.dropFirst()).trimmingCharacters(in:.whitespacesAndNewlines)
        guard !label.isEmpty else { return item }
        let box = item.box
        let inset = box.width * 1.6 / (CGFloat(label.count) + 1.6)
        return Fragment(text:label,box:CGRect(x:box.minX+inset,y:box.minY,width:box.width-inset,height:box.height))
    }

    static func match(_ text:String,custom:[String:String]) -> String? {
        let label = text.trimmingCharacters(in:.whitespacesAndNewlines)
        let key = Lexicon.key(label)
        if let exact = custom[key] ?? terms[key] { return exact }
        if isParameter(label) { return label }
        if let exact = Lexicon.match(label,custom:custom,domain:terms) { return exact }
        let words = label.split(whereSeparator:\.isWhitespace).map(String.init)
        guard (2...20).contains(words.count) else { return nil }
        var output = [String]()
        var i = 0
        // Translate only a fully understood row. A partial match must not eat a
        // track name, preset name or a value belonging to the next knob.
        while i < words.count {
            var found = false
            for end in stride(from:min(i+5,words.count),through:i+1,by:-1) {
                let phrase = words[i..<end].joined(separator:" ")
                let colon = phrase.hasSuffix(":") || phrase.hasSuffix("：")
                let k = Lexicon.key(colon ? String(phrase.dropLast()) : phrase)
                if let translation = custom[k] ?? terms[k] {
                    output.append(translation + (colon ? "：" : ""))
                } else if end-i <= 2 && isParameter(phrase) {
                    output.append(phrase)
                } else { continue }
                i = end
                found = true
                break
            }
            if !found { return nil }
        }
        return output.joined(separator:" ")
    }

    private static let data = """
#工程与编曲
Session=工程|New Session=新建工程|Open Session=打开工程|Save Session=保存工程|Session Setup=工程设置|Project Settings=工程设置|Project Tempo=工程速度
New Song=新建乐曲|Song Setup=乐曲设置|Song=乐曲|Arrangement=编曲|Arrange=编排|Arrangement View=编曲视图|Session View=会话视图
Track View=音轨视图|Edit Window=编辑窗口|Mix Window=混音窗口|Timeline=时间线|Transport=走带控制|Transport Bar=走带控制栏|Control Bar=控制栏
Ruler=标尺|Playhead=播放头|Locator=定位点|Locators=定位点|Left Locator=左定位点|Right Locator=右定位点|Marker=标记
Markers=标记|Add Marker=添加标记|Marker Track=标记轨|Loop=循环|Loop Region=循环区域|Cycle=循环播放|Cycle Mode=循环模式
Repeat=重复|Tempo=速度|Tempo Track=速度轨|Tempo Map=速度图|Tap Tempo=点按测速|Tap=点按|Metronome=节拍器
Click=节拍声|Click Track=节拍轨|Count In=预备拍|Count-in=预备拍|Time Signature=拍号|Key Signature=调号|Key=调性
Signature=拍号|Beat=拍|Beats=拍|Bar=小节|Bars=小节|Bars and Beats=小节与节拍|Ticks=刻度
Timecode=时间码|Grid=网格|Snap=吸附|Snap to Grid=吸附到网格|Snap Mode=吸附模式|Smart Snap=智能吸附|Follow=跟随
Catch Playhead=跟随播放头|Go to Beginning=回到开头|Rewind=快退|Fast Forward=快进|Return to Zero=返回起点|Playback=回放|Play=播放
Stop=停止|Pause=暂停|Record=录音|Recording=录音|Play from Start=从头播放
#音轨与编辑
Track=音轨|Tracks=音轨|Track Name=音轨名称|Track Header=音轨头|Track List=音轨列表|Track Height=音轨高度|Track Color=音轨颜色
Track Icon=音轨图标|New Track=新建音轨|New Tracks=新建音轨|Add Track=添加音轨|Insert Track=插入音轨|Delete Track=删除音轨|Remove Track=移除音轨
Duplicate Track=复制音轨|Rename Track=重命名音轨|Hide Track=隐藏音轨|Show All Tracks=显示所有音轨|Freeze=冻结|Unfreeze=解冻|Freeze Track=冻结音轨
Unfreeze Track=解冻音轨|Flatten=拼合|Flatten Track=拼合音轨|Group Tracks=音轨编组|Group Track=编组轨|Folder Track=文件夹轨|Instrument Track=乐器轨
Audio Track=音频轨|MIDI Track=MIDI 轨|FX Track=效果轨|FX Channel=效果通道|Return Track=返回轨|Aux Track=辅助轨|Master Track=主控轨
Master Fader=主推子|Drum Track=鼓轨|Track Stack=轨道堆栈|Summing Stack=求和堆栈|Folder Stack=文件夹堆栈|Global Tracks=全局轨道|Region=片段
Regions=片段|Clip=片段|Clips=片段|Audio Clip=音频片段|MIDI Clip=MIDI 片段|Pattern=样式|Patterns=样式
Event=事件|Events=事件|Part=声部|Parts=声部|Take=录音遍次|Takes=录音遍次|Take Folder=录音遍次文件夹
Take Lane=录音分轨|Comping=拼接录音|Comp=压缩|Split=拆分|Split at Playhead=在播放头处拆分|Join=合并|Glue=粘合
Consolidate=合并片段|Crop Clip=裁剪片段|Trim=修剪|Trim Start=修剪起点|Trim End=修剪终点|Slip=滑移|Nudge=微移
Shuffle=推移|Ripple Edit=波纹编辑|Fade In=淡入|Fade Out=淡出|Crossfade=交叉淡化|Crossfades=交叉淡化|Fade Length=淡化长度
Clip Gain=片段增益|Region Gain=片段增益|Normalize=归一化|Reverse=反转|Time Stretch=时间伸缩|Time Stretching=时间伸缩|Stretch=伸缩
Transient=瞬态|Transients=瞬态|Slice=切片|Slice to New MIDI Track=切片到新 MIDI 轨|Detect Transients=检测瞬态|Pitch Shift=移调|Pitch Correction=音高校正
Transpose=移调|Fine Tune=微调音高|Fine Tuning=音高微调|Tune=调音|Tuning=调音|Detune=失谐|Pitch=音高
Formant=共振峰|Formants=共振峰
#录音与音频设备
Audio=音频|Audio Settings=音频设置|Audio Setup=音频设置|Audio Preferences=音频偏好设置|Audio Device=音频设备|Audio Interface=音频接口|Audio Driver=音频驱动
Device Type=设备类型|Driver Type=驱动类型|Audio Device Type=音频设备类型|Audio Input Device=音频输入设备|Audio Output Device=音频输出设备|Input Device=输入设备|Output Device=输出设备
Audio Input=音频输入|Audio Output=音频输出|Audio Engine=音频引擎|Core Audio=Core Audio|Sample Rate=采样率|Sample Frequency=采样频率|Bit Depth=位深度
Bit Resolution=位分辨率|Buffer Size=缓冲区大小|I/O Buffer Size=输入输出缓冲区大小|Process Buffer Range=处理缓冲区范围|Latency=延迟|Low Latency Mode=低延迟模式|Input Latency=输入延迟
Output Latency=输出延迟|Overall Latency=总延迟|Latency Compensation=延迟补偿|Delay Compensation=延迟补偿|Plugin Delay Compensation=插件延迟补偿|Plug-in Delay Compensation=插件延迟补偿|Recording Delay=录音延迟
Input Config=输入配置|Output Config=输出配置|Input Routing=输入路由|Output Routing=输出路由|Record Enable=启用录音|Record Enabled=已启用录音|Record Arm=录音待命
Arm=录音待命|Arm Recording=录音待命|Disarm=取消录音待命|Arm for Recording=录音待命|Record Mode=录音模式|Input Monitoring=输入监听|Software Monitoring=软件监听
Direct Monitoring=直通监听|Monitor=监听|Monitoring=监听|Monitor In=输入监听|Monitor Out=监听输出|Overdub=叠录|MIDI Overdub=MIDI 叠录
Punch In=切入录音|Punch Out=切出录音|Auto Punch=自动切入切出|Pre-Roll=预卷|Post-Roll=后卷|Pre Roll=预卷|Post Roll=后卷
Record Quantization=录音量化|Replace Recording=替换录音|Loop Recording=循环录音|Sample Format=采样格式|Multi-Output=多输出|Multichannel=多通道|Audio Connections=音频连接
Devices=设备|Device=设备|Clock Source=时钟源|Sync=同步|External Sync=外部同步|MIDI Clock=MIDI 时钟
#MIDI 与乐理
Piano Roll=钢琴卷帘|Piano Roll Editor=钢琴卷帘编辑器|MIDI Editor=MIDI 编辑器|Key Editor=键盘编辑器|Drum Editor=鼓编辑器|Score Editor=乐谱编辑器|Score=乐谱
Notation=记谱|Step Sequencer=步进音序器|Step Input=步进输入|Step Recording=步进录音|Sequencer=音序器|Step=步进|Steps=步数
Note=音符|Notes=音符|Note On=音符开启|Note Off=音符关闭|Note Length=音符长度|Note Value=音符时值|Note Repeat=音符重复
Note Velocity=音符力度|Velocity=力度|Release Velocity=释放力度|Velocity Curve=力度曲线|Velocity Range=力度范围|Velocity Sensitivity=力度灵敏度|Quantize=量化
Quantization=量化|Input Quantize=输入量化|Time Quantize=时间量化|Pitch Quantize=音高量化|Quantize Settings=量化设置|Quantize Strength=量化强度|Strength=强度
Swing=摇摆|Groove=律动|Groove Pool=律动池|Humanize=人性化|Randomize=随机化|Legato=连奏|Staccato=断奏
Articulation=奏法|Articulations=奏法|Aftertouch=触后|Channel Pressure=通道压力|Poly Pressure=复音压力|Pitch Bend=弯音|Pitch Wheel=弯音轮
Mod Wheel=调制轮|Modulation Wheel=调制轮|Sustain Pedal=延音踏板|Expression=表情|Breath=气息|Control Change=控制器变化|Program Change=音色切换
Bank Select=音色库选择|MIDI Channel=MIDI 通道|MIDI Input=MIDI 输入|MIDI Output=MIDI 输出|MIDI Learn=MIDI 学习|Learn MIDI CC=MIDI 控制器学习|MIDI Mapping=MIDI 映射
MIDI Map Mode=MIDI 映射模式|MIDI Controller=MIDI 控制器|MIDI Settings=MIDI 设置|MIDI Effects=MIDI 效果|MIDI FX=MIDI 效果|MIDI Port=MIDI 端口|MPE Settings=MPE 设置
Arpeggiator=琶音器|Arpeggio=琶音|Chord=和弦|Chords=和弦|Chord Track=和弦轨|Chord Pads=和弦打击垫|Chord Progression=和弦进行
Scale=音阶|Scale Mode=音阶模式|Major=大调|Minor=小调|Chromatic=半音阶|Root Note=根音|Root Key=根音
Octave=八度|Octaves=八度|Semitone=半音|Semitones=半音|Interval=音程|Inversion=转位|Triplet=三连音
Dotted=附点|Length=长度|Duration=时值|Gate Length=门限时长|Probability=概率|Chance=概率|Chord Trigger=和弦触发器
Note Expression=音符表情|MIDI Transform=MIDI 变换|MIDI Thru=MIDI 直通
#混音与路由
Mix=混合|Mixer=调音台|Mixing=混音|Mix Console=调音台|MixConsole=调音台|Console=调音台|Channel=通道
Channels=通道|Channel Strip=通道条|Channel Strips=通道条|Channel Settings=通道设置|Volume=音量|Level=电平|Levels=电平
Gain=增益|Gain Reduction=增益衰减|Input Gain=输入增益|Output Gain=输出增益|Trim Gain=微调增益|Input Level=输入电平|Output Level=输出电平
Input=输入|Output=输出|Inputs=输入|Outputs=输出|Pan=声像|Panning=声像调节|Pan Law=声像法则
Pan Mode=声像模式|Stereo Pan=立体声声像|Stereo Balance=立体声平衡|Balance=平衡|Fader=推子|Faders=推子|Solo=独奏
Solo Safe=独奏保护|Mute=静音|Unmute=取消静音|Mute All=全部静音|Solo in Place=原位独奏|Bypass=旁通|Bypass All=全部旁通
Enable=启用|Disable=停用|Active=启用|Routing=路由|Routing Matrix=路由矩阵|Route=路由|Bus=总线
Buses=总线|Buss=总线|Mix Bus=混音总线|Master Bus=主总线|Send=发送|Sends=发送|Send Level=发送电平
Send Effects=发送效果|Return=返回|Returns=返回|Return Level=返回电平|Aux=辅助|Auxiliary=辅助|Insert=插入
Inserts=插入效果|Insert Effects=插入效果|Audio Effects=音频效果|Audio FX=音频效果|Effects=效果|Effect=效果|FX Chain=效果链
Effects Rack=效果器架|FX Rack=效果器架|Rack=机架|Chain=效果链|Pre-Fader=推子前|Post-Fader=推子后|Post-Pan=声像后
Pre Fader=推子前|Post Fader=推子后|Master=主控|Master Volume=主音量|Master Output=主输出|Main Out=主输出|Stereo Out=立体声输出
Stereo Output=立体声输出|Control Room=控制室|Cue=提示监听|Cue Mix=耳机监听混音|Cue Volume=提示监听音量|Headphones=耳机|Talkback=对讲
Input Source=输入源|Mono=单声道|Stereo=立体声|Dual Mono=双单声道|Surround=环绕声|Mid/Side=中侧声道|Mid Side=中侧声道
Mid=中声道|Side=侧声道|Sides=侧声道|Stereo Width=立体声宽度|Width=宽度|Stereo Spread=立体声扩展|Spread=扩展
Polarity=极性|Phase=相位|Phase Invert=相位反转|Invert Phase=反相|Phase Inversion=相位反转|Phase Correlation=相位相关性|Left=左
Right=右|Left Channel=左声道|Right Channel=右声道
#自动化与控制
Automation=自动化|Automation Mode=自动化模式|Automation Lane=自动化轨道|Automation Clip=自动化片段|Automation Write=写入自动化|Automation Read=读取自动化|Show Automation=显示自动化
Track Automation=音轨自动化|Region Automation=片段自动化|Read=读取|Write=写入|Touch=触碰|Latch=锁存|Trim Mode=微调模式
Automation Curve=自动化曲线|Control Surface=控制器表面|Mapping=映射|Learn=学习|Macro=宏控制|Macros=宏控制|Macro Controls=宏控制器
Modulation=调制|Modulation Amount=调制量|Parameter=参数|Parameters=参数|Link=联动|Unlink=取消联动|Adaptive=自适应
Amount=量|Range=范围|Depth=深度|Speed=速度|Rate=速率|Curve=曲线|Shape=形状
Resolution=分辨率
#均衡与动态
EQ=均衡器|Equalizer=均衡器|Channel EQ=通道均衡器|Parametric EQ=参量均衡器|Graphic EQ=图示均衡器|Dynamic EQ=动态均衡器|Linear Phase EQ=线性相位均衡器
Linear Phase=线性相位|Natural Phase=自然相位|Minimum Phase=最小相位|Zero Latency=零延迟|Band=频段|Bands=频段|Frequency=频率
Freq=频率|Frequency Range=频率范围|Center Frequency=中心频率|Cutoff Frequency=截止频率|Cutoff=截止频率|Cutoff Freq=截止频率|Resonance=共振
Bandwidth=带宽|Slope=斜率|Filter=滤波器|Filters=滤波器|Filter Type=滤波器类型|Low Cut=低切|High Cut=高切
Low Pass=低通|High Pass=高通|Band Pass=带通|Band Stop=带阻|Low-Pass=低通|High-Pass=高通|Band-Pass=带通
Lowpass=低通|Highpass=高通|Bandpass=带通|High Pass Filter=高通滤波器|Low Pass Filter=低通滤波器|Low Shelf=低架|High Shelf=高架
Low Shelving=低频搁架|High Shelving=高频搁架|Bell=钟形|Notch=陷波|Tilt Shelf=倾斜搁架|Brickwall=砖墙|Peak=峰值
Peaking=峰形|Bass=低频|Treble=高频|Low=低频|High=高频|Low Mid=中低频|High Mid=中高频
Sub Bass=超低频|Air=空气感|Presence=临场感|Spectrum=频谱|Analyzer=分析仪|Spectrum Analyzer=频谱分析仪|Pre EQ=均衡前
Post EQ=均衡后|Dynamics=动态处理|Compressor=压缩器|Compression=压缩|Multiband Compressor=多段压缩器|Multiband Dynamics=多段动态处理|Limiter=限制器
Limiting=限制|Expander=扩展器|Expansion=扩展|Gate=门限|Noise Gate=噪声门|Noise Floor=噪声底|De-Esser=齿音消除器
DeEsser=齿音消除器|Transient Shaper=瞬态塑形器|Threshold=阈值|Ratio=压缩比|Knee=拐点|Soft Knee=软拐点|Hard Knee=硬拐点
Attack=起音|Attack Time=起音时间|Release=释放|Release Time=释放时间|Auto Release=自动释放|Hold=保持|Hold Time=保持时间
Makeup=补偿增益|Make Up=补偿增益|Makeup Gain=补偿增益|Make-Up Gain=补偿增益|Auto Gain=自动增益|Auto Makeup=自动补偿|Sidechain=侧链
Side Chain=侧链|Side-Chain=侧链|Sidechain Input=侧链输入|Side Chain Input=侧链输入|External Sidechain=外部侧链|Sidechain Filter=侧链滤波器|Sidechain EQ=侧链均衡
Sidechain Listen=侧链监听|Lookahead=前瞻|Look Ahead=前瞻|Look-Ahead=前瞻|Detector=检测器|Detection=检测|Detection Mode=检测模式
Stereo Link=立体声联动|Channel Link=通道联动|Parallel Compression=并行压缩|Dry Mix=干声混合|Ceiling=输出上限|Output Ceiling=输出上限|True Peak Limiting=真峰值限制
Dynamic Range=动态范围|Crossover=分频|Crossover Frequency=分频频率|Dynamic Phase=动态相位
#空间与创意效果
Reverb=混响|Reverberation=混响|Room=房间|Room Size=房间大小|Size=空间大小|Hall=大厅|Plate=板式混响
Spring=弹簧混响|Chamber=混响室|Ambience=环境声|Decay=衰减|Decay Time=衰减时间|Reverb Time=混响时间|Pre-Delay=预延迟
Pre Delay=预延迟|Predelay=预延迟|Damping=阻尼|Diffusion=扩散|Early Reflections=早期反射|Late Reflections=后期反射|Density=密度
Distance=距离|Convolution=卷积|Impulse Response=脉冲响应|Dry=干声|Wet=湿声|Dry/Wet=干湿比|Wet/Dry=干湿比
Dry Wet=干湿比|Wet Mix=湿声混合|Dry Level=干声电平|Wet Level=湿声电平|Mix Level=混合电平|Delay=延迟|Delay Time=延迟时间
Delay Left=左声道延迟|Delay Right=右声道延迟|Feedback=反馈|Ping Pong=乒乓延迟|Ping Pong Delay=乒乓延迟|Stereo Delay=立体声延迟|Tape Delay=磁带延迟
Echo=回声|Repeats=重复次数|Tempo Sync=速度同步|Sync Rate=同步速率|Time=时间|Offset=偏移|Chorus=合唱
Flanger=镶边|Phaser=移相|Tremolo=震音|Vibrato=颤音|Rotary Speaker=旋转扬声器|Distortion=失真|Saturation=饱和
Saturator=饱和器|Drive=驱动|Overdrive=过载|Fuzz=法兹失真|Wave Shaper=波形塑形器|Waveshaper=波形塑形器|Soft Clip=软削波
Hard Clip=硬削波|Clipping=削波|Soft Clipping=软削波|Tape=磁带|Tube=电子管|Warmth=温暖度|Tone=音色
Color=音色|Character=特性|Bias=偏置|Harmonics=谐波|Exciter=激励器|Enhancer=增强器|Bit Crusher=位深破碎器
Bitcrusher=位深破碎器|Downsample=降采样|Amp=放大器|Amplifier=放大器|Cabinet=箱体|Pedalboard=效果器踏板组|Noise Reduction=降噪
Denoise=降噪|De-click=去咔嗒声|De-hum=去嗡声
#合成与采样
Synth=合成器|Synthesizer=合成器|Instrument=乐器|Instruments=乐器|Software Instrument=软件乐器|Virtual Instrument=虚拟乐器|External Instrument=外部乐器
Sampler=采样器|Sampling=采样|Sample=采样|Samples=采样|Sample Start=采样起点|Sample End=采样终点|Loop Start=循环起点
Loop End=循环终点|Loop Mode=循环模式|One Shot=单次触发|One-Shot=单次触发|Retrigger=重新触发|Trigger=触发|Zone=区域
Zones=区域|Key Range=键区范围|Key Tracking=键盘跟踪|Keytrack=键盘跟踪|Keyboard Tracking=键盘跟踪|Round Robin=轮替采样|Root=根音
Mapping Editor=映射编辑器|Wave Editor=波形编辑器|Group Editor=编组编辑器|Waveform=波形|Waveforms=波形|Oscillator=振荡器|Oscillators=振荡器
Osc=振荡器|Osc A=振荡器 A|Osc B=振荡器 B|Oscillator A=振荡器 A|Oscillator B=振荡器 B|Sub Oscillator=次振荡器|Sub=次振荡器
Noise=噪声|White Noise=白噪声|Pink Noise=粉红噪声|Sine=正弦波|Saw=锯齿波|Sawtooth=锯齿波|Square=方波
Triangle=三角波|Pulse=脉冲波|Pulse Width=脉冲宽度|Wavetable=波表|Wavetable Position=波表位置|WT Pos=波表位置|Unison=齐奏
Voices=声部数|Voice=声部|Polyphony=复音数|Voicing=发声方式|Poly=复音|Monophonic=单音|Polyphonic=复音
Portamento=滑音|Glide=滑音|Glide Time=滑音时间|Coarse=粗调|Coarse Tune=音高粗调|Fine=微调|Phase Offset=相位偏移
Random Phase=随机相位|Random=随机|Blend=混合|Warp=音频伸缩|Warp Mode=伸缩模式|FM from B=由 B 调频|FM from A=由 A 调频
Frequency Modulation=频率调制|Amplitude Modulation=振幅调制|Ring Modulation=环形调制|Envelope=包络|Envelopes=包络|Env=包络|Amp Envelope=振幅包络
Filter Envelope=滤波包络|Envelope Amount=包络量|Sustain=延音|Sustain Level=延音电平|LFO Rate=低频振荡速率|LFO Shape=低频振荡波形|LFO Speed=低频振荡速度
LFO Amount=低频振荡量|Mod Matrix=调制矩阵|Modulation Matrix=调制矩阵|Matrix=矩阵|Source=源|Destination=目标|Mod Source=调制源
Mod Wheel Range=调制轮范围|Mod Amount=调制量|Bipolar=双极|Unipolar=单极|Granular=粒子合成|Grain Size=粒子大小|Grain Density=粒子密度
Arp=琶音器|Patch=音色|Patches=音色|Preset=预置|Presets=预置|Factory Presets=出厂预置|User Presets=用户预置
Load Preset=载入预置|Save Preset=保存预置|Init Preset=初始化预置|Initialize Preset=初始化预置|Previous Preset=上一个预置|Next Preset=下一个预置|Bank=音色库
Sound Library=声音资源库|Library=资源库|Libraries=资源库|Snapshot=快照|Snapshots=快照|Purge=清理采样|Purge All Samples=清空全部采样
Reload All Samples=重新载入全部采样|Instrument Rack=乐器架|Multi Rack=多乐器架|Instrument Options=乐器选项|Output Section=输出区|Instrument Header=乐器标题栏|Edit Mode=编辑模式
#母带与导出
Mastering=母带处理|Mastering Assistant=母带助手|Loudness=响度|Loudness Meter=响度表|Loudness Range=响度范围|Integrated=综合|Integrated Loudness=综合响度
Short Term=短时|Short-Term=短时|Short Term Loudness=短时响度|Momentary=瞬时|Momentary Loudness=瞬时响度|True Peak=真峰值|True Peak Level=真峰值电平
Sample Peak=采样峰值|Peak Level=峰值电平|Peak Hold=峰值保持|RMS Level=均方根电平|Meter=电平表|Metering=电平测量|Headroom=余量
Target Loudness=目标响度|Gain Match=增益匹配|Reference=参考|Reference Track=参考轨|Maximizer=响度最大化器|Imager=声像扩展器|Stereo Imaging=立体声成像
Oversampling=过采样|Dither=抖动|Dithering=添加抖动|Noise Shaping=噪声整形|Bounce=缩混|Bounce in Place=原位缩混|Bounce Project or Section=缩混工程或所选区域
Bounce Selection=缩混所选内容|Mixdown=混缩|Export Audio=导出音频|Export Audio Mixdown=导出音频混缩|Export Audio/Video=导出音频或视频|Export MIDI=导出 MIDI|Export Stems=导出分轨
Stems=分轨|Stem Separation=分轨分离|Split Stereo=拆分立体声|Interleaved=交错|Render=渲染|Render As=渲染为|Render Queue=渲染队列
Render Settings=渲染设置|Render Start=渲染起点|Render Length=渲染长度|Render Tail=渲染尾音|Render Bounds=渲染范围|Render to File=渲染到文件|Include Audio Tail=包含音频尾音
Tail=尾音|Offline=离线|Realtime=实时|Real-time=实时|Real-Time Export=实时导出|Sample Rate Conversion=采样率转换|File Type=文件类型
Audio Format=音频格式|File Format=文件格式|Bit Rate=比特率|Encoding=编码|Quality=质量|Audio File=音频文件|Audio Files=音频文件
Include Return and Master Effects=包含返回轨和主控效果
#插件缩写与参数
Thresh=阈值|Att=起音|Atk=起音|Rel=释放|Dec=衰减|Sus=延音|GR=增益衰减|Comp Ratio=压缩比
HPF=高通滤波器|LPF=低通滤波器|BPF=带通滤波器|Lo Cut=低切|Hi Cut=高切|Lo Shelf=低架|Hi Shelf=高架
Lo Freq=低频频率|Hi Freq=高频频率|Band Gain Scale=频段增益比例|Stereo Placement=立体声定位|Band Placement=频段定位
SC Input=侧链输入|SC Filter=侧链滤波器|Key Input=触发输入|Key Listen=触发监听|Ext Sidechain=外部侧链
External Side Chain=外部侧链|Ext In=外部输入|Auto Makeup Gain=自动补偿增益|Make-Up=补偿增益|In Gain=输入增益|Out Gain=输出增益
Max Gain=最大增益|Out Ceiling=输出上限|Attenuation=衰减量|Stereo Independence=立体声独立度|Transient Emphasis=瞬态增强
Output Level Meter=输出电平表|Loudness Target=响度目标|Peak Reduction=峰值衰减|Gain Match Bypass=旁通时匹配增益
Boost=提升|Filter Gain=滤波增益|Punch=冲击力|Impact=冲击感|Clarity=清晰度|Dynamics Processing=动态处理|Excitation=激励
VCA Mode=VCA 模式|Opto=光电|Vocal=人声|Vocals=人声|Drums=鼓组|Guitar=吉他|Bass Guitar=贝斯|Keys=键盘
Pitch Drift=音高漂移|Pitch Modulation=音高调制|Pitch Center=音高中心|Correction Speed=校正速度|Retune Speed=重调速度
Flex Tune=弹性调音|Tracking=跟踪|Formant Shift=共振峰偏移|Throat Length=声道长度|Vibrato Depth=颤音深度
Sound Source=音源|Noise Oscillator=噪声振荡器|WT Position=波表位置|Rand=随机|Coarse Pitch=音高粗调|Glide Rate=滑音速率
Osc 1=振荡器 1|Osc 2=振荡器 2|Osc 3=振荡器 3|Osc1=振荡器 1|Osc2=振荡器 2|Osc3=振荡器 3|Mod=调制
Env 1=包络 1|Env 2=包络 2|Env 3=包络 3|Env1=包络 1|Env2=包络 2|Env3=包络 3|Env Amount=包络量
Key Trk=键盘跟踪|Vel=力度|Vol=音量|Pitch Bend Range=弯音范围|PB Range=弯音范围|Pitch Range=音高范围
Voices Max=最大声部数|Max Voices=最大声部数|Voice Limit=声部上限|CPU Load=处理器负载|Disk Streaming=磁盘流式读取
Mic Position=麦克风位置|Mic Positions=麦克风位置|Close Mic=近场麦克风|Room Mic=环境麦克风|Output Channel=输出通道
Quick Load=快速加载|Batch Re-Save=批量重新保存|Reset Markers=重置标记|Update Sample Pool=更新采样池|Output Routing Matrix=输出路由矩阵
#工作站与插件
Plug-in=插件|Plug-ins=插件|Plugin=插件|Plugins=插件|Plug-in Manager=插件管理器|Plugin Manager=插件管理器|Manage Plugins=管理插件
Plugin Database=插件数据库|Plug-in Sources=插件来源|Rescan=重新扫描|Rescan All=全部重新扫描|Scan for Plugins=扫描插件|VST Instruments=VST 乐器|VST Effects=VST 效果
Audio Units=音频单元|Plugin Delay=插件延迟|Plugin Settings=插件设置|Show Plug-in Window=显示插件窗口|Smart Controls=智能控制|Live Loops=实时循环乐段|Apple Loops=Apple 循环乐段
Loop Browser=循环乐段浏览器|Drummer=鼓手|Drum Machine Designer=鼓机设计器|Drum Kit Designer=鼓组设计器|Flex Time=弹性时间|Flex Pitch=弹性音高|Flex Mode=弹性模式
Quick Sampler=快速采样器|Channel Strip Setting=通道条设置|Track Alternatives=备选音轨|Track Inspector=音轨检查器|Region Inspector=片段检查器|Inspector=检查器|Musical Typing=音乐键盘
Show Musical Typing=显示音乐键盘|Smart Tempo=智能速度|Record MIDI=录制 MIDI|Audio From=音频来自|Audio To=音频发送至|MIDI From=MIDI 来自|MIDI To=MIDI 发送至
Insert Audio Track=插入音频轨|Insert MIDI Track=插入 MIDI 轨|Insert Return Track=插入返回轨|Create MIDI Clip=创建 MIDI 片段|Scene=场景|Scenes=场景|Launch=启动
Launch Mode=启动模式|Launch Quantization=启动量化|Clip View=片段视图|Device View=设备视图|Clip Slot=片段槽|Clip Launch=启动片段|Stop All Clips=停止全部片段
Capture MIDI=捕获 MIDI|Capture and Insert Scene=捕获并插入场景|Back to Arrangement=返回编曲|Arrangement Record=编曲录音|Session Record=会话录音|Automation Arm=自动化待写|Follow Action=跟随动作
Warp Markers=时间伸缩标记|Warp Marker=时间伸缩标记|Warp From Here=从此处开始时间伸缩|Drum Rack=鼓架|Audio Effect Rack=音频效果架|EQ Eight=八段均衡器|Auto Filter=自动滤波器
Glue Compressor=总线压缩器|Simpler=简易采样器|Collect All and Save=收集全部并保存|Channel Rack=通道机架|Playlist=播放列表|Browser=浏览器|Graph Editor=图形编辑器
Pattern Mode=样式模式|Song Mode=乐曲模式|Add Channel=添加通道|New Pattern=新建样式|Split by Channel=按通道拆分|Make Unique=创建独立副本|Create Automation Clip=创建自动化片段
Link to Controller=链接到控制器|Route to This Track=路由至此轨|Route to This Track Only=仅路由至此轨|Sidechain to This Track=侧链至此轨|Channel Settings Window=通道设置窗口|Consolidate This Track=合并此音轨|Sample Editor=采样编辑器
AudioWarp=音频变速|Audio Bend=音频弯曲|Musical Mode=音乐模式|Pool=媒体池|MediaBay=媒体库|Lower Zone=下方区域|Project Window=工程窗口
Project Setup=工程设置|Studio Setup=工作室设置|VST Connections=VST 连接|VST Audio System=VST 音频系统|Render in Place=原位渲染|Add Instrument Track=添加乐器轨|Add Audio Track=添加音频轨
Add MIDI Track=添加 MIDI 轨|Add FX Channel Track=添加效果通道轨|Arranger Track=编曲轨|Scratch Pad=草稿区|Show Page=演出页面|Start Page=起始页|External Devices=外部设备
Transform to Audio Track=转换为音频轨|Transform to Instrument Track=转换为乐器轨|Event FX=事件效果|Bend Marker=弯曲标记|Audio I/O Setup=音频输入输出设置|Mix Window Views=混音窗口视图|Edit Window Views=编辑窗口视图
Elastic Audio=弹性音频|Beat Detective=节拍侦测器|Playback Engine=回放引擎|I/O Setup=输入输出设置|Hardware Setup=硬件设置|Clip List=片段列表|Smart Tool=智能工具
Slip Mode=滑移模式|Grid Mode=网格模式|Spot Mode=定位模式|Shuffle Mode=推移模式|Track Manager=音轨管理器|Track Control Panel=音轨控制面板|Mixer Control Panel=调音台控制面板
Media Item=媒体对象|Media Items=媒体对象|Item Properties=对象属性|Item FX=对象效果|Item=对象|Actions=动作|Action List=动作列表
ReaScript=ReaScript|FX Browser=效果浏览器|Band Solo=频段独奏|Band Gain=频段增益|Band Frequency=频段频率|Dynamic Gain=动态增益|Dynamic Range Control=动态范围控制
Auto Threshold=自动阈值|Analyzer Range=分析仪范围|Spectrum Grab=频谱抓取|Band Controls=频段控制|Solo Band=独奏频段|Full Screen Mode=全屏模式|Processing Mode=处理模式
Output Pan=输出声像|Delta=差值监听|Unity Gain=单位增益|Learn Noise Profile=学习噪声特征|Master Assistant=母带助手|Match EQ=均衡匹配|Adaptive Release=自适应释放
Release Character=释放特性|Separation=分离度|Style=风格|Monitor Only=仅监听|Difference=差值|Analog=模拟|Digital=数字
Link Channels=联动通道|Split Band=分频段|Wide Band=宽频段|Range Reduction=范围衰减|Smooth=平滑|Smoothing=平滑度|Gain Scale=增益比例
"""
}

enum BlenderVocabulary {
    static let entries = TermEntry.parse(data,domain:.blender)
    static let terms = Dictionary(entries.map { (Lexicon.key($0.source),$0.target) },uniquingKeysWith:{ a,_ in a })

    private static let data = """
#工作区与视图
Layout=布局|Modeling=建模|Sculpting=雕刻|UV Editing=UV 编辑|Texture Paint=纹理绘制|Shading=着色方式|Animation=动画
Rendering=渲染|Compositing=合成|Geometry Nodes=几何节点|Scripting=脚本|Outliner=大纲视图|Scene=场景|Scene Collection=场景集合
Collection=集合|View Layer=视图层|Object=物体|Object Mode=物体模式|Edit Mode=编辑模式|Sculpt Mode=雕刻模式|Pose Mode=姿态模式
View=视图|Viewport=视口|3D Viewport=3D 视口|User Perspective=用户透视|Viewport Shading=视口着色|Viewport Display=视图显示
Camera=摄像机|Light=灯光|Cube=立方体|Transform=变换|Delta Transform=增量变换|Scale=缩放|Rotation=旋转|Location=位置
Motion Paths=运动路径|Custom Properties=自定义属性|Visibility=可见性|Relations=关系|Origin=原点|Apply Scale=应用缩放
#建模与修改器
Mesh=网格|Vertex=顶点|Vertices=顶点|Edge=边|Edges=边|Face=面|Faces=面|Normals=法线|Extrude=挤出|Extrude Region=挤出区域
Inset Faces=内插面|Bevel=倒角|Bridge Edge Loops=桥接循环边|Loop Cut=环切|Loop Cut and Slide=环切并滑移|Knife=切割
Subdivide=细分|Merge by Distance=按距离合并|Recalculate Outside=重新计算外侧|Shade Smooth=平滑着色|Shade Flat=平直着色
Modifiers=修改器|Add Modifier=添加修改器|Subdivision Surface=细分曲面|Solidify=实体化|Mirror=镜像|Array=阵列|Boolean=布尔
Decimate=精简|Remesh=重构网格|Shrinkwrap=缩裹|Geometry=几何数据|Weight Paint=权重绘制|Vertex Groups=顶点组|Armature=骨架
#材质与节点
Material=材质|Material Properties=材质属性|Shader Editor=着色器编辑器|Node Editor=节点编辑器|Use Nodes=使用节点
Principled BSDF=原理化 BSDF|Base Color=基础色|Metallic=金属度|Roughness=粗糙度|Alpha=透明度|Emission=自发光
Normal Map=法线贴图|Image Texture=图像纹理|Noise Texture=噪波纹理|Color Ramp=颜色渐变|Texture Coordinate=纹理坐标
Material Output=材质输出|Group Input=组输入|Group Output=组输出|Join Geometry=合并几何数据|Set Position=设置位置
Instance on Points=实例化于点上|Realize Instances=实例转几何体|Distribute Points on Faces=在面上分布点|Set Material=设置材质
#渲染与动画
Render=渲染|Render Image=渲染图像|Render Animation=渲染动画|Render Engine=渲染引擎|Sampling=采样|Max Samples=最大采样数
Denoise=降噪|Ambient Occlusion=环境光遮蔽|Light Paths=光程|Color Management=色彩管理|Motion Blur=运动模糊|Depth of Field=景深
Render Properties=渲染属性|Output Properties=输出属性|Frame Range=帧范围|Frame Rate=帧率|Keyframe=关键帧|Insert Keyframe=插入关键帧
Graph Editor=曲线编辑器|Dope Sheet=摄影表|Timeline=时间轴|Playback=回放|Extensions=扩展|Add-ons=插件|Install from Disk=从磁盘安装
"""
}
