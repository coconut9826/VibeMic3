import Foundation
import CoreBluetooth
import IOBluetooth

// One delegate for each connection, so delayed callbacks cannot revive an old session.
final class Pipe:NSObject,IOBluetoothRFCOMMChannelDelegate {
    weak var owner:Radio?
    var channel:IOBluetoothRFCOMMChannel?
    var parser=Decoder()
    func rfcommChannelOpenComplete(_ c:IOBluetoothRFCOMMChannel!,status:IOReturn){
        DispatchQueue.main.async { self.owner?.opened(self,status) }
    }
    func rfcommChannelClosed(_ c:IOBluetoothRFCOMMChannel!){
        DispatchQueue.main.async { self.owner?.ended(self) }
    }
    func rfcommChannelData(_ c:IOBluetoothRFCOMMChannel!,data p:UnsafeMutableRawPointer!,length:Int){
        guard let p,length>0,length<=65536 else{return}
        let time=uptimeMS(), data=Data(bytes:p,count:length)
        DispatchQueue.main.async { self.owner?.feed(self,data,time) }
    }
}
final class Radio:NSObject,CBCentralManagerDelegate {
    var trace:(String)->Void={_ in}
    var reportAt=0, reported=0
    var status:(String,Bool)->Void={_,_ in}
    var button:(Slot,Int)->Void={_,_ in}
    var manager:CBCentralManager?
    var pipe:Pipe?
    var deadline=0, warm=0, lastFrame=0
    var nowMS:()->Int=uptimeMS
    private var silent=false
    // The headset profile can suspend media for the whole dictation session.
    // Only an actual transport failure invalidates a live control connection.
    func checkChannel(at time:Int,open:Bool){
        if !open {
            drop(ready ? "按键通道断开 · 等待重试":"通道打开超时 · 等待重试")
            return
        }
        deadline=time+1000
        if !silent && time-lastFrame>=2200 {
            silent=true
            trace("音频帧暂停 · 按键通道保持监听")
        }
    }
    var enabled=false, ready=false
    var timer:Timer?
    func start(){
        enabled=true
        status("正在初始化蓝牙",false)
        if manager==nil {manager=CBCentralManager(delegate:self,queue:.main)}
        _=IOBluetoothDevice.pairedDevices()
        deadline=uptimeMS()+2000
        timer?.invalidate()
        timer=Timer.scheduledTimer(withTimeInterval:0.5,repeats:true){[weak self] _ in self?.tick()}
    }
    func stop(){
        enabled=false;timer?.invalidate();drop("已暂停")
    }
    func drop(_ message:String){
        let old=pipe;pipe=nil;ready=false;silent=false;lastFrame=0;warm=0
        old?.owner=nil;old?.channel?.close()
        deadline=uptimeMS()+6000
        status(message,false)
    }
    func centralManagerDidUpdateState(_ central:CBCentralManager){
        guard enabled else{return}
        if central.state != .poweredOn { drop(central.state == .unauthorized ? "请允许蓝牙权限":"蓝牙不可用") }
        else {deadline=uptimeMS()+2000}
    }
    func tick(){
        let now=uptimeMS()
        guard enabled,manager?.state == .poweredOn,now>=deadline else{return}
        if let s=pipe {
            let open=s.channel?.isOpen()==true
            if open && !ready { opened(s,0) }
            checkChannel(at:now,open:open)
            return
        }
        deadline=now+5000
        let devices=(IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []).filter{
            $0.isConnected() && ($0.name ?? "").hasPrefix("DJI Mic 3 TX")
        }
        guard devices.count==1,let device=devices.first else {
            status(devices.isEmpty ? "等待 Mic 3 连接":"请仅连接一枚 Mic 3",false);return
        }
        let records=device.services as? [IOBluetoothSDPServiceRecord] ?? []
        guard records.contains(where:{ r in
            var id:BluetoothRFCOMMChannelID=0
            return r.getServiceName()=="TOTA" && r.getRFCOMMChannelID(&id)==0 && id==12
        }) else {status("未发现 TOTA 12",false);return}
        let s=Pipe();s.owner=self;pipe=s;s.parser.trace=trace;reported=0;reportAt=now
        status("正在连接通道 12",false)
        deadline=now+12000
        var ch:IOBluetoothRFCOMMChannel?
        let code=device.openRFCOMMChannelAsync(&ch,withChannelID:12,delegate:s)
        s.channel=ch;trace("通道 12 请求返回 "+String(format:"0x%08X",code))
        if code != 0 {drop("通道忙 · 等待重试")}
    }
    func opened(_ s:Pipe,_ code:IOReturn){
        guard s===pipe else{return}
        trace("通道打开回调 "+String(format:"0x%08X",code))
        guard code==0 else {drop("连接失败 · 等待重试");return}
        guard !ready else{return}
        ready=true
        lastFrame=nowMS()
        warm=lastFrame+1200
        deadline=lastFrame+1000
        status("Mic 3 按键通道已连接",true)
    }
    func ended(_ s:Pipe){if s===pipe {drop("连接中断 · 等待重试")}}
    func feed(_ s:Pipe,_ data:Data,_ t:Int){
        guard s===pipe else{return}
        let before=s.parser.frames
        let actions=s.parser.read(data,at:t)
        if s.parser.frames>before {
            if silent {trace("音频帧恢复 · 按键监听未中断");silent=false}
            lastFrame=t
        }
        if t-reportAt>=15000 {
            trace("数据流 · 近 15 秒新增 \(s.parser.frames-reported) 帧")
            reported=s.parser.frames;reportAt=t
        }
        guard !actions.isEmpty else{return}
        guard ready else {trace("过滤 · 通道尚未打开");return}
        guard t>=warm else {trace("过滤 · 连接预热中，稍后再按");return}
        let delay=nowMS()-t
        guard delay>=0,delay<170 else {trace("过滤 · 处理延迟 \(delay) ms");return}
        if silent || t-lastFrame>=2200 {trace("无音频帧 · 正常分发按键")}
        for a in actions {button(a,t)}
    }
}
