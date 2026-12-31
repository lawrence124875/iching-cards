import SwiftUI
import WidgetKit

// 謙卦「今日一卦」iOS 桌面小工具（對應 Android scripts/android_widget/QiWidget.kt）。
// App 把今天的卦寫進 App Group（qg_w_*；沒有 App Group 時經鑰匙圈 QianShared）；這裡比對日期，存的不是今天就顯示「翻開今天的卦」，
// 並在零點排一筆 timeline，隔天自動變回未翻狀態。點一下打開 App（首頁「今日」分頁）。

struct Palette {
  let bg, border, gold, text, sub: Color
  static func of(_ scheme: ColorScheme) -> Palette {
    func c(_ hex: UInt32) -> Color {
      Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    return scheme == .dark
      ? Palette(bg: c(0x26242E), border: c(0x7E6A52), gold: c(0xC9A45C), text: c(0xE8D9B0), sub: c(0xA89F8C))
      : Palette(bg: c(0xFBF7EE), border: c(0xA8957B), gold: c(0x946C2A), text: c(0x2E2922), sub: c(0x6E6555))
  }
}

struct DailyEntry: TimelineEntry {
  let date: Date
  let drawn: Bool
  let lines: String
  let name: String
  let tip: String
  let title: String
  let prompt: String
}

private func dayKey(_ d: Date) -> String {
  let f = DateFormatter()
  f.locale = Locale(identifier: "en_US_POSIX")
  f.calendar = Calendar(identifier: .gregorian)
  f.dateFormat = "yyyy-MM-dd"
  return f.string(from: d)
}

private func entry(at date: Date) -> DailyEntry {
  let d = QianGroup.granted.flatMap { UserDefaults(suiteName: $0) }
  let shared = d == nil ? QianShared.load() : nil
  func s(_ k: String) -> String { d?.string(forKey: "qg_w_" + k) ?? shared?["qg_w_" + k] as? String ?? "" }
  let lines = s("lines")
  let title = s("title")
  var prompt = s("prompt")
  // 原因代碼：W1＝讀不到 App 資料（側載沒給共用權限）；W2＝可共用但 App 還沒存過
  if d == nil && shared == nil { prompt = "小工具讀不到 App 資料，請先開一次 App (W1)" }
  else if s("day").isEmpty { prompt = "請先開一次 App (W2)" }
  return DailyEntry(
    date: date,
    drawn: s("day") == dayKey(date) && lines.count == 6,
    lines: lines, name: s("name"), tip: s("tip"),
    title: title.isEmpty ? "今日一卦" : title,
    prompt: prompt.isEmpty ? "翻開今天的卦" : prompt)
}

struct Provider: TimelineProvider {
  func placeholder(in context: Context) -> DailyEntry { entry(at: Date()) }

  func getSnapshot(in context: Context, completion: @escaping (DailyEntry) -> Void) {
    completion(entry(at: Date()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<DailyEntry>) -> Void) {
    let now = Date()
    let cal = Calendar.current
    let midnight = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86400))
    let after = midnight.addingTimeInterval(60)
    let next = cal.date(byAdding: .day, value: 1, to: midnight) ?? midnight.addingTimeInterval(86400)
    completion(Timeline(entries: [entry(at: now), entry(at: after)], policy: .after(next)))
  }
}

/// 六爻（由下而上，1 = 陽）。
struct LinesView: View {
  let lines: String
  let color: Color

  var body: some View {
    GeometryReader { g in
      let bar = g.size.height / 6 * 0.55
      let gap = (g.size.height - bar * 6) / 5
      VStack(spacing: gap) {
        ForEach(0..<6, id: \.self) { row in
          let i = 5 - row
          let yang = Array(lines).indices.contains(i) && Array(lines)[i] == "1"
          if yang {
            RoundedRectangle(cornerRadius: bar / 3).fill(color).frame(height: bar)
          } else {
            HStack(spacing: g.size.width * 0.16) {
              RoundedRectangle(cornerRadius: bar / 3).fill(color)
              RoundedRectangle(cornerRadius: bar / 3).fill(color)
            }.frame(height: bar)
          }
        }
      }
    }
  }
}

struct QianguaWidgetView: View {
  var entry: DailyEntry
  @Environment(\.widgetFamily) var family
  @Environment(\.colorScheme) var scheme

  var body: some View {
    let p = Palette.of(scheme)
    let small = family == .systemSmall
    content(p, small: small)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      .containerBackground(for: .widget) { p.bg }
  }

  @ViewBuilder
  func content(_ p: Palette, small: Bool) -> some View {
    if small {
      VStack(alignment: .leading, spacing: 6) {
        Text(entry.title).font(.caption2).foregroundColor(p.sub).lineLimit(1)
        if entry.drawn {
          LinesView(lines: entry.lines, color: p.gold).frame(width: 40, height: 40)
          Text(entry.name).font(.subheadline.bold()).foregroundColor(p.gold).lineLimit(2).minimumScaleFactor(0.8)
        } else {
          Spacer(minLength: 0)
          Text(entry.prompt).font(.headline).foregroundColor(p.gold).lineLimit(3).minimumScaleFactor(0.8)
          Spacer(minLength: 0)
        }
      }
    } else {
      HStack(alignment: .center, spacing: 14) {
        if entry.drawn {
          LinesView(lines: entry.lines, color: p.gold).frame(width: 56, height: 60)
        } else {
          LinesView(lines: "001000", color: p.border).frame(width: 56, height: 60).opacity(0.5)
        }
        VStack(alignment: .leading, spacing: 3) {
          Text(entry.title).font(.caption).foregroundColor(p.sub).lineLimit(1)
          Text(entry.drawn ? entry.name : entry.prompt)
            .font(.headline).foregroundColor(p.gold).lineLimit(2)
          if entry.drawn && !entry.tip.isEmpty {
            Text(entry.tip).font(.footnote).foregroundColor(p.text).lineLimit(3)
          }
        }
      }
    }
  }
}

@main
struct QianguaWidget: Widget {
  let kind = "QianguaWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: Provider()) { e in
      QianguaWidgetView(entry: e)
    }
    .configurationDisplayName(entry(at: Date()).title)
    .description(entry(at: Date()).prompt)
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}
