import SwiftUI
import AppKit
import ApplicationServices

final class Hub:ObservableObject {
    let radio=Radio()
    let log:Diagnostics
    var logWindow:NSWindow?
    func showLog(){
        if logWindow==nil {
            let w=NSWindow(contentViewController:NSHostingController(rootView:LogPanel(log:log,hub:self)))
            w.title="Vibe Mic 3 · 诊断日志";w.isReleasedWhenClosed=false
            w.setContentSize(NSSize(width:710,height:480));w.center()
            logWindow=w
        }
        logWindow?.makeKeyAndOrderFront(nil)
    }
    func mapping(){
        let keys=Slot.allCases
        log.add("映射 · "+keys.map{$0.rawValue+(settings.map[$0]==nil ? " 未绑定":" 已绑定")}.joined(separator:" / "))
    }
    let storage:UserDefaults
    @Published var settings:Settings {
        didSet {
            if let data=try? JSONEncoder().encode(settings) {storage.set(data,forKey:"mapping.v2")}
            cancelTap();active=false;log.add("映射已修改 · 发送关闭，需重新开启");mapping()
        }
    }
    @Published var editing:Slot?
    @Published var shortcutIssue:String?
    @Published var connected=false
    @Published var message="等待连接"
    @Published var active=false { didSet {if oldValue != active {cancelTap();log.add(active ? "发送已开启":"发送已关闭 · 仅试按")}} }
    @Published var access=Focus.authorized
    @Published var feedback:Feedback?
    @Published var waiting=false
    @Published var pulse=0
    @Published var last="等待按键，试按时不会发送快捷键"
    @Published var paused=false
    var icon: NSStatusBarButton?
    init(storage:UserDefaults = .standard){
        self.storage=storage
        log=Diagnostics(url:storage === UserDefaults.standard ? Diagnostics.file:nil)
        settings=Settings.load(storage)
        log.add("启动 0.1.4 · 仅试按 · "+permission())
        mapping()
        radio.trace={ [weak self] line in self?.log.add(line) }
        radio.status={ [weak self] msg,ok in
            guard let self else{return}
            if self.message != msg {self.log.add("蓝牙 · "+msg)}
            if !ok {self.cancelTap()}
            self.message=msg;self.connected=ok
            self.icon?.toolTip="Vibe Mic 3 · "+msg
            self.icon?.appearsDisabled = !ok
        }
        radio.button={ [weak self] in self?.receive($0,$1) }
    }
    func save(_ s:Shortcut,for slot:Slot){
        guard s.valid else {shortcutIssue="请使用组合键或功能键";return}
        settings.map[slot]=s;editing=nil;shortcutIssue=nil
    }
    func permission()->String {
        switch Focus.access {
        case .allowed:return "辅助功能与投递权限正常"
        case .denied:return "未获辅助功能授权"
        case .waitingForPost:return "系统尚未允许投递事件，请重新授权后重启"
        }
    }
    private var pending:DispatchWorkItem?
    private var firstTime:Int?
    private var previousFocus:Focus?
    private var firstIssue:String?
    private var generation=0
    private let interval=420
    func cancelTap(){
        waiting=false;generation+=1;pending?.cancel();pending=nil;firstTime=nil;previousFocus=nil;firstIssue=nil
    }
    func receive(_ event:Slot,_ time:Int){
        if event == .record {
            if firstTime != nil {log.add("录制键打断等待中的配对键单击");cancelTap()}
            deliver(.record,time);return
        }
        if let first=firstTime,time-first<=interval {
            let focus=previousFocus,issue=firstIssue
            cancelTap()
            deliver(.double,time,focus,issue)
            return
        }
        if firstTime != nil {completeTap()}
        firstTime=time;waiting=true;pulse+=1
        if active {
            previousFocus=Focus.current(since:time,blocked:{self.firstIssue=$0.rawValue})
            if NSApp.isActive {firstIssue="请切换到目标应用后再按"}
        }
        let token=generation
        let work=DispatchWorkItem { [weak self] in
            guard let self,self.generation==token else{return}
            self.completeTap()
        }
        pending=work
        DispatchQueue.main.asyncAfter(deadline:.now()+Double(max(0,time+interval-uptimeMS()))/1000,execute:work)
    }
    private func completeTap(){
        guard let first=firstTime else{return}
        let focus=previousFocus,issue=firstIssue
        cancelTap()
        guard uptimeMS()-first<interval+170 else {log.add("配对键单击已过期");return}
        deliver(.pair,first,focus,issue)
    }
    private func deliver(_ event:Slot,_ time:Int,_ focus:Focus?=nil,_ issue:String?=nil){
        let key=event
        let label=Date().formatted(date:.omitted,time:.standard)+"   "+event.rawValue
        func finish(_ reason:String){
            feedback=Feedback(slot:event,shortcut:settings.map[key]?.keycaps.joined() ?? "未绑定",outcome:reason)
            pulse+=1
            last=label+" · "+reason
            log.add("处理 · "+key.rawValue+" · "+reason)
        }
        guard let s=settings.map[key] else {finish("未绑定，请选择快捷键");return}
        guard s.valid else {finish("绑定无效，请重新录制");return}
        guard editing==nil,!paused else {finish("录制中或已暂停");return}
        guard active else {finish("试按 · 发送开关已关闭"+(Focus.authorized ? "":" · "+permission()));return}
        guard Focus.authorized else {finish(permission());active=false;return}
        guard !NSApp.isActive else {finish("工具在前台，请切换到目标应用后再按");return}
        if let issue {finish(issue);return}
        var target=focus
        if event == .record {
            target=Focus.current(since:time,blocked:{finish($0.rawValue)})
        }
        guard let target else{return}
        let outcome=target.send(s)
        finish(outcome.rawValue)
    }
    func refresh(){
        let allowed=Focus.authorized
        if access != allowed {access=allowed;log.add(permission())}
        if !access && active {active=false}
        icon?.image=NSImage(systemSymbolName:paused ? "pause.circle":active ? "mic.fill":"mic",accessibilityDescription:"Vibe Mic 3")
    }
}
struct Dashboard:View {
    @ObservedObject var hub:Hub
    let tick=Timer.publish(every:1,on:.main,in:.common).autoconnect()
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack(spacing:12){
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:56,height:56)
                VStack(alignment:.leading,spacing:5){
                    Text("Vibe Mic 3").font(.title.bold())
                    HStack{Circle().fill(hub.connected ? Color.green:.orange).frame(width:8,height:8);Text(hub.message).foregroundStyle(.secondary)}
                }
                Spacer()
                Button(hub.paused ? "继续监听":"暂停"){
                    hub.paused.toggle()
                    if hub.paused {hub.radio.stop()} else {hub.radio.start()}
                    hub.refresh()
                }
                Button("重连"){hub.paused=false;hub.radio.stop();hub.radio.start()}
            }
            VStack(alignment:.leading,spacing:12){
                HStack{
                    Text("按键映射").font(.headline)
                    Spacer()
                    Text("单击或双击均需快速松开").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(Slot.allCases,id:\.self){ slot in
                    Divider()
                    HStack{
                        Text(slot.rawValue)
                        Spacer()
                        Menu {
                            Button("听写   ⌃⌥D"){hub.save(.standard(.dictate),for:slot)}
                            Button("回车   ↩"){hub.save(.standard(.send),for:slot)}
                            Button("撤销   ⌘Z"){hub.save(.standard(.undo),for:slot)}
                            Button("Esc"){hub.save(Shortcut(53),for:slot)}
                            Divider()
                            Button("禁用"){hub.settings.map[slot]=nil;hub.editing=nil;hub.shortcutIssue=nil}
                        } label:{Text(hub.settings.map[slot]?.keycaps.joined() ?? "未绑定")}.frame(width:122)
                        Button(hub.editing==slot ? "取消":"录制"){
                            hub.cancelTap();hub.active=false;hub.shortcutIssue=nil
                            hub.editing=hub.editing==slot ? nil:slot
                        }
                    }
                }
                Text(hub.shortcutIssue ?? (hub.editing==nil ? "请勿长按配对键，以免进入配对模式。":"请按下快捷键，按 Esc 取消。")).font(.callout).foregroundStyle(.secondary)
            }.padding(16).background(.quaternary.opacity(0.55),in:RoundedRectangle(cornerRadius:14))
            FeedbackCard(hub:hub)
            Divider()
            HStack{
                Toggle("发送快捷键",isOn:$hub.active).toggleStyle(.switch).disabled(!hub.access || hub.editing != nil || hub.paused)
                Spacer()
                if !hub.access {
                    Button("授权辅助功能"){
                        _=AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
                        if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"){NSWorkspace.shared.open(url)}
                    }
                } else {Text("辅助功能已授权").foregroundStyle(.secondary)}
            }
            Text("快捷键作用于前台应用。改动绑定或重启后，请重新开启发送。").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack{
                Button("诊断日志"){hub.showLog()}
                Button("恢复默认"){hub.editing=nil;hub.settings=Settings();hub.shortcutIssue=nil}
                Spacer()
                Button("退出"){NSApp.terminate(nil)}
                Button("收起到菜单栏"){NSApp.keyWindow?.close()}.buttonStyle(.borderedProminent)
            }
        }.padding(24).frame(width:492)
        .background(KeyRecorder(hub:hub,recording:hub.editing))
        .onReceive(tick){_ in hub.refresh()}
        .onChange(of:hub.active){_,_ in hub.refresh()}
    }
}
final class Delegate:NSObject,NSApplicationDelegate,NSWindowDelegate {
    var item:NSStatusItem!
    var window:NSWindow!
    let hub=Hub()
    func applicationDidFinishLaunching(_ notification:Notification){
        item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        hub.icon=item.button;hub.refresh()
        item.button?.target=self;item.button?.action=#selector(showPanel)
        window=NSWindow(contentViewController:NSHostingController(rootView:Dashboard(hub:hub)))
        window.title="Vibe Mic 3 · 蓝牙版";window.styleMask=[.titled,.closable]
        window.setContentSize(NSSize(width:492,height:602));window.isReleasedWhenClosed=false;window.delegate=self;window.center()
        hub.radio.start()
        if !CommandLine.arguments.contains("--background"){showPanel()}
    }
    @objc func showPanel(){NSApp.activate(ignoringOtherApps:true);window.makeKeyAndOrderFront(nil)}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {showPanel();return true}
    func windowWillClose(_ notification:Notification){hub.editing=nil;hub.shortcutIssue=nil}
    func applicationWillTerminate(_ notification:Notification){hub.radio.stop()}
}
