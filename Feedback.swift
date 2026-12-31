import SwiftUI

struct Feedback {
    let slot:Slot
    let shortcut:String
    let outcome:String
    let stamp=Date()
}
struct FeedbackCard:View {
    @ObservedObject var hub:Hub
    var body:some View {
        let waiting=hub.waiting
        let item=waiting ? nil:hub.feedback
        let slot=item?.slot
        let tint:Color=waiting ? .orange:slot == .record ? .red:slot == .double ? .purple:slot == nil ? .secondary:.blue
        let title=waiting ? "配对键":slot == nil ? "等待按键":slot == .record ? "录制键":"配对键"
        HStack(spacing:12){
            Image(systemName:waiting ? "ellipsis":slot == .record ? "record.circle.fill":slot == nil ? "hand.tap":"link")
                .font(.system(size:23,weight:.medium)).foregroundStyle(tint)
                .frame(width:44,height:44).background(tint.opacity(0.13),in:Circle())
                .symbolEffect(.bounce,value:hub.pulse)
            VStack(alignment:.leading,spacing:5){
                HStack(spacing:8){
                    Text(title).font(.system(size:18,weight:.semibold))
                    if let slot {
                        Text(slot == .double ? "双击 ×2":"单击 ×1").font(.headline)
                            .padding(.horizontal,9).padding(.vertical,3).background(tint.opacity(0.17),in:Capsule())
                        Text(item?.shortcut ?? "").font(.headline)
                    }
                    Spacer()
                    if let item {
                        Text(item.stamp.formatted(date:.omitted,time:.standard)).monospacedDigit().foregroundStyle(.secondary)}
                }
                Text(waiting ? "已按一次，等待第二次点击…":item?.outcome ?? "短按录制键，或单击、双击配对键")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
        }.padding(.horizontal,14).frame(height:82)
        .background(tint.opacity(0.075),in:RoundedRectangle(cornerRadius:14))
        .overlay(RoundedRectangle(cornerRadius:14).stroke(tint.opacity(0.28)))
        .accessibilityElement(children:.combine)
    }
}
