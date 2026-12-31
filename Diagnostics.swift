import SwiftUI
import AppKit

final class Diagnostics:ObservableObject {
    @Published private(set) var lines:[String]=[]
    @Published var problem=""
    private let url:URL?
    private let clock=DateFormatter()
    init(url:URL?=nil){
        self.url=url
        clock.dateFormat="MM-dd HH:mm:ss.SSS"
        if let url,let text=try? String(contentsOf:url,encoding:.utf8) {
            lines=text.split(separator:"\n").suffix(300).map(String.init)
        }
    }
    static var file:URL {
        FileManager.default.urls(for:.libraryDirectory,in:.userDomainMask)[0].appendingPathComponent("Logs/VibeMic3/diagnostic.log")
    }
    private var pending=false
    func add(_ line:String){
        lines.append(clock.string(from:Date())+"  "+line)
        if lines.count>300 {lines.removeFirst(lines.count-300)}
        if url != nil && !pending {
            pending=true
            DispatchQueue.main.async {self.pending=false;self.persist()}
        }
    }
    func clear(){lines=[];persist()}
    var text:String {lines.joined(separator:"\n")}
    func persist(){
        guard let url else{return}
        do {
            try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            try Data(text.utf8).write(to:url,options:.atomic)
            try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
            problem=""
        } catch {problem="无法写入文件，当前仅保存在内存中。"}
    }
}
struct LogPanel:View {
    @ObservedObject var log:Diagnostics
    @ObservedObject var hub:Hub
    @State private var copied=false
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            HStack{
                Text("诊断日志").font(.title2.bold())
                Spacer()
                Button(copied ? "已复制":"复制日志"){
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(log.text,forType:.string)
                    copied=true
                    DispatchQueue.main.asyncAfter(deadline:.now()+1.5){copied=false}
                }
                Button("清空"){log.clear()}
            }
            HStack{
                Label(hub.message,systemImage:"antenna.radiowaves.left.and.right")
                Spacer()
                Text(hub.access ? "权限正常":"未获发键权限")
                Text(hub.active ? "发送已开启":"仅试按").foregroundStyle(hub.active ? Color.green:Color.orange)
            }
            ScrollView {
                Text(log.lines.reversed().joined(separator:"\n")).font(.system(size:12,design:.monospaced))
                    .textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(12)
            }.background(.quaternary,in:RoundedRectangle(cornerRadius:10))
            Text(log.problem.isEmpty ? "新记录在上方。仅在本机保留最近 300 行，不记录音频、输入文本或窗口标题。":log.problem).foregroundStyle(.secondary)
            Text("试按可在这里查看。测试实际发送时，请先切换到目标应用，再按麦克风按键。").font(.callout)
        }.padding(20).frame(minWidth:620,minHeight:390)
    }
}
