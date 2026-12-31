import Foundation
func tests(){
    var checks=0
    func check(_ condition:Bool,_ name:String){
        if !condition {fatalError(name)}
        checks+=1;print("PASS",name)
    }
    func packet(_ hex:String)->Data{
        let bytes=stride(from:0,to:hex.count,by:2).map{ UInt8(hex.dropFirst($0).prefix(2),radix:16)! }
        return Data([0xaa,0x40,UInt8(bytes.count)]+bytes+[165])
    }
    let pair=packet("0180070738190e0f0101")
    var decoder=Decoder()
    check(decoder.read(packet("018007072d190a080101")+packet("018011111a190b150200001704ffffffff070100"),at:0).isEmpty,"静置")
    var events=[Slot]()
    for (i,hex) in ["018007072f190c080101","018011111c190d150200001704ffffffff070100","0180070738190e0f0101","0180070739190f0f0101","018007073a19100f0101","01800707321911060101","01800707321912060100","01801111221913150200001704ffffffff070100"].enumerated(){
        for byte in packet(hex){events+=decoder.read(Data([byte]),at:i*1000)}
    }
    check(events == [.pair,.pair,.pair,.record,.record],"八个实机短包逐字节回放")
    check(decoder.read(pair+pair,at:9000)==[.pair],"去重")
    check(decoder.read(packet("0180070739190f0f0101"),at:9060).isEmpty,"防连击")
    check(decoder.read(pair.dropLast()+Data([0]),at:11000).isEmpty,"损坏尾字节")
    var frame=Data([170,66,113,1,128,122,116])
    frame.append(Data(repeating:0,count:621));frame.append(165)
    check(decoder.read(frame+pair,at:12000)==[.pair] && decoder.frames==5,"混合长短帧")
    var s=Settings()
    check(s.map[.record]==nil && s.map[.pair] == .standard(.dictate),"默认映射")
    s.map[.record]=Shortcut(36)
    s.map[.double]=Shortcut(6,.maskCommand)
    let copy=try! JSONDecoder().decode(Settings.self,from:JSONEncoder().encode(s))
    check(copy.map==s.map,"三种动作独立持久化")
    var d=Decoder()
    let rec=packet("01800707321911060101"),off=packet("01800707321912060100")
    check(d.read(rec,at:0)==[.record] && d.read(off,at:210).isEmpty && d.read(rec,at:600)==[.record],"录制键只单击")
    check(d.read(pair,at:800)==[.pair] && d.read(packet("0180070739190f0f0101"),at:1000)==[.pair],"配对键允许连续两次")
    check(!Shortcut(2).valid && Shortcut(36).valid,"普通字符拦截")
    let seq=Shortcut.standard(.dictate).strokes
    check(seq.count==6 && seq.filter{$0.pressed}.count==3 && seq.last?.flags==[],"组合键按下与释放")
    if CommandLine.arguments.contains("--system-test") {check(Focus.events(for:.standard(.dictate)).count==6,"仅构造系统事件")}
    let radio=Radio(), pipe=Pipe()
    var now=10000, actual=[Slot]()
    radio.pipe=pipe
    radio.nowMS={now}
    radio.button={a,_ in actual.append(a)}
    radio.opened(pipe,0)
    func input(_ bytes:Data,_ ms:Int){
        now=ms
        radio.feed(pipe,bytes,now)
    }
    input(frame,10300)
    input(rec,12000)
    radio.checkChannel(at:14500,open:true)
    input(off,17730)
    input(pair,19899)
    check(actual == [.record,.record,.pair],"重现听写开始、暂停 5730 ms 后结束、再隔 2169 ms 按配对键")
    radio.checkChannel(at:100000,open:true)
    input(rec,100001)
    input(packet("0180070739190f0f0101"),100250)
    input(packet("018007073a19100f0101"),100450)
    check(radio.ready && radio.pipe===pipe && actual.suffix(3).elementsEqual([.record,.pair,.pair]),"长时间无帧仍保留录制和配对双击报告")
    input(frame+off,101000)
    check(actual.count==7 && actual.last == .record,"恢复首帧不重新预热")
    radio.feed(pipe,pair,100800)
    check(actual.count==7,"仍阻止过期事件")
    radio.checkChannel(at:102000,open:false)
    input(rec,103000)
    check(!radio.ready && radio.pipe==nil && actual.count==7,"断线后不分发旧通道按键")
    let fresh=Pipe()
    radio.pipe=fresh;radio.opened(fresh,0)
    now=103010;radio.feed(fresh,rec,now);now=106000;radio.feed(fresh,off,now)
    check(actual.count==8 && actual.last == .record,"初次预热拦截，之后无首帧也可控制")
    print(checks,"checks passed")
}

import SwiftUI
func uiTest(){
    let name="test.vibe."+UUID().uuidString
    let store=UserDefaults(suiteName:name)!
    defer{store.removePersistentDomain(forName:name)}
    let hub=Hub(storage:store)
    let vc=NSHostingController(rootView:Dashboard(hub:hub))
    let window=NSWindow(contentViewController:vc)
    window.setContentSize(NSSize(width:492,height:602))
    hub.editing = .pair
    hub.save(Shortcut(7,.maskCommand),for:.pair)

    hub.save(Shortcut(36),for:.record)
    let next=Hub(storage:store)
    precondition(!next.active && next.settings.map[.pair]==Shortcut(7,.maskCommand))
    next.receive(.record,uptimeMS())
    precondition(next.last.contains("试按"))
    precondition(next.feedback?.slot == .record)
    let t=uptimeMS()
    next.receive(.pair,t)
    precondition(next.waiting)
    next.receive(.pair,t+180)
    precondition(next.last.contains("双击") && next.last.contains("未绑定"))
    precondition(!next.waiting && next.feedback?.slot == .double)
    RunLoop.main.run(until:Date().addingTimeInterval(0.5))
    precondition(next.last.contains("双击"))
    next.receive(.pair,uptimeMS())
    RunLoop.main.run(until:Date().addingTimeInterval(0.5))
    precondition(next.last.contains("配对键单击"))
    precondition(!next.waiting && next.feedback?.slot == .pair)
    print("PASS 录制单击、配对等待、配对双击与单击反馈")
    next.receive(.pair,uptimeMS())
    next.cancelTap()
    let last=next.last
    RunLoop.main.run(until:Date().addingTimeInterval(0.5))
    precondition(last==next.last)
    let legacy=#"{"split":true,"map":["配对键",{"key":2,"modifiers":786432},"电源键 · 状态 1",{"key":36,"modifiers":0}]}"#
    store.removeObject(forKey:"mapping.v2")
    store.set(Data(legacy.utf8),forKey:"mapping.v1")
    let migrated=Settings.load(store)
    precondition(migrated.map[.record]==Shortcut(36) && migrated.map[.pair]?.key==2 && migrated.map[.double]==nil)
    print("PASS 旧映射迁移、配对键单双击互斥、取消等待")
    precondition(next.log.text.contains("未绑定") && next.log.text.contains("发送开关已关闭"))
    var decoder=Decoder()
    decoder.trace={next.log.add($0)}
    let report=Data([170,64,10,1,128,7,7,56,25,14,15,1,1,165])
    _=decoder.read(report+report,at:1000)
    precondition(next.log.text.contains("收到配对键") && next.log.text.contains("忽略重复"))
    let logView=NSHostingController(rootView:LogPanel(log:next.log,hub:next))
    let panel=NSWindow(contentViewController:logView)
    panel.setContentSize(NSSize(width:710,height:480))
    precondition(logView.view.fittingSize.width<=710)
    for i in 0...310 {next.log.add("test "+String(i))}
    precondition(next.log.lines.count==300)
    next.log.clear()
    precondition(next.log.lines.isEmpty)
    print("PASS 诊断面板、接收、过滤、试按、未绑定、限长和清空")
    hub.editing = .double
    RunLoop.main.run(until:Date().addingTimeInterval(0.3))
    let size=vc.view.fittingSize
    print("PASS 试按、设置恢复、窗口布局",size)
    precondition(size.width<=494 && size.height<=602 && size.height>200)
    hub.editing=nil
}
