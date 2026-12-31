import Foundation
public enum TapAction: String, Sendable, CaseIterable { case dictate, send, undo }
enum Slot:String,CaseIterable,Codable {
    case record="录制键单击", pair="配对键单击", double="配对键双击"
}
struct Settings:Codable {
    var map:[Slot:Shortcut]=[.pair:.standard(.dictate)]
    static func load(_ store:UserDefaults)->Settings {
        if let bytes=store.data(forKey:"mapping.v2"),let saved=try? JSONDecoder().decode(Self.self,from:bytes){return saved}
        enum Old:String,Codable {case pair="配对键", power="电源键", one="电源键 · 状态 1", zero="电源键 · 状态 0"}
        struct Legacy:Codable {let split:Bool;let map:[Old:Shortcut]}
        guard let data=store.data(forKey:"mapping.v1"),let old=try? JSONDecoder().decode(Legacy.self,from:data) else{return Settings()}
        var settings=Settings()
        settings.map[.pair]=old.map[.pair]
        settings.map[.record]=old.split ? (old.map[.one] ?? old.map[.zero]) : old.map[.power]
        return settings
    }
}
enum DeliveryStatus:String {
    case denied="缺少辅助功能权限", secure="安全输入已开启", window="前台窗口不可用或已切换", activity="键盘或鼠标正在使用", expired="事件已过期", posted="已向系统投递，目标应用未确认"
}
func localized(_ str:String,comment:String="")->String {str}
func uptimeMS()->Int {Int(ProcessInfo.processInfo.systemUptime*1000)}

struct Decoder {
    var trace:(String)->Void={_ in}
    private var bytes=[UInt8]()
    private var previous=[UInt8]()
    private var lastRecord = -1000, lastPair = -1000
    private(set) var frames=0
    mutating func read(_ data:Data,at time:Int)->[Slot] {
        bytes.append(contentsOf:data)
        var i=0, result=[Slot]()
        defer {bytes.removeFirst(i)}
        while bytes.count-i>=3 {
            guard bytes[i]==0xaa,bytes[i+1]&0xfc==0x40 else {i+=1;continue}
            let n=Int(bytes[i+1]&3)*256+Int(bytes[i+2])+4
            guard bytes.count-i>=n else {break}
            guard bytes[i+n-1]==0xa5 else {i+=1;continue}
            defer {i+=n}
            if n==629 && bytes[i+3...i+6].elementsEqual([1,128,122,116]) {frames+=5}
            guard n==14 else {if n<65 {trace("收到 \(n) 字节状态包，忽略")};continue}
            let r=Array(bytes[i+3..<i+13])
            let tail=r.suffix(3).map{String(format:"%02X",$0)}.joined(separator:" ")
            guard r.prefix(4).elementsEqual([1,128,7,7]),r[5]==25 else {trace("未知 14 字节报告，头部不匹配 · "+tail);continue}
            guard r != previous else {trace("忽略重复报告 · "+tail);continue}
            previous=r
            let event:Slot
            switch Array(r.suffix(3)) {
            case [15,1,1]:event = .pair
            case [6,1,1],[6,1,0]:event = .record
            case [8,1,1]:trace("收到启动报告");continue
            default:trace("未识别的短包 · "+tail);continue
            }
            trace("收到"+(event == .pair ? "配对键":"录制键")+"报告 · "+tail)
            if event == .record {
                guard time-lastRecord>=420 else {trace("录制键仅支持单击，忽略连击");continue}
                lastRecord=time
            } else {
                guard time-lastPair>=65 else {trace("忽略配对键抖动");continue}
                lastPair=time
            }
            result.append(event)
        }
        return result
    }
}
