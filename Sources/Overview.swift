import SwiftUI
import Charts

/// The overview always describes the entire library, even during a search.
struct LibraryOverview: View {
    let library: Library

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:24) {
                HStack(alignment:.firstTextBaseline) {
                    Text("数据概览").font(.system(size:22,weight:.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if let date = library.lastScan {
                        Text("上次检查 \(date, format:.dateTime.hour().minute())")
                            .font(.callout.monospacedDigit()).foregroundStyle(Color.secondary)
                    }
                }
                if library.lastScan == nil && library.skills.isEmpty {
                    ProgressView("正在读取技能库…").frame(maxWidth:.infinity).padding(.vertical,48)
                } else {
                    SourceBreakdown(library:library)
                    HStack(spacing:12) {
                        OverviewShortcut(library:library,scope:.favorites)
                        OverviewShortcut(library:library,scope:.promptShelf)
                    }
                    RecentAdditions(library:library)
                }
            }
            .disabled(library.writingPrompt)
            .frame(maxWidth:DetailLayout.maxWidth,alignment:.leading)
            .padding(.horizontal,DetailLayout.margin).padding(.top,24).padding(.bottom,32)
            .frame(maxWidth:.infinity)
            .compactVerticalScroller()
        }
    }
}

private struct SourceSlice: Identifiable {
    let origin: Origin
    let count: Int
    let name: String
    var id: Origin {origin}
    var color: Color {
        switch origin {
        case .mine: Color.libraryBlack
        case .plugin: Color(white:0.4)
        case .system: Color(white:0.8)
        }
    }
}

private struct SourceBreakdown: View {
    let library: Library
    private let ringWidth: CGFloat = 5

    var body: some View {
        let total = library.count(in:.all)
        let sources = library.sidebarOrder.arrange(Origin.allCases.map(Scope.source)).compactMap { scope -> SourceSlice? in
            guard case .source(let origin) = scope else {return nil}
            return SourceSlice(origin:origin,count:library.count(in:scope),name:library.displayName(for:scope))
        }
        HStack(spacing:20) {
            Button {library.openOverviewScope(.all)} label: {
                ZStack {
                    if total == 0 {
                        Circle().strokeBorder(Color.libraryBlack.opacity(0.08),lineWidth:ringWidth)
                    } else {
                        Chart(sources.filter { $0.count > 0 }) { slice in
                            SectorMark(angle:.value("技能数",slice.count),innerRadius:.inset(ringWidth),
                                       angularInset:slice.count == total ? 0 : 1.3)
                                .cornerRadius(ringWidth / 2).foregroundStyle(slice.color)
                        }
                        .chartLegend(.hidden)
                        .allowsHitTesting(false).accessibilityHidden(true)
                    }
                    VStack(spacing:2) {
                        Text(total,format:.number)
                            .font(.system(size:30,weight:.semibold,design:.rounded))
                            .monospacedDigit().minimumScaleFactor(0.55)
                        Text(library.displayName(for:.all))
                            .font(.callout).foregroundStyle(Color.secondary)
                    }
                    .lineLimit(1).frame(width:84)
                }
                .frame(width:136,height:136).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("查看全部技能")
            .accessibilityLabel(library.displayName(for:.all))
            .accessibilityValue("\(total)")
            VStack(spacing:2) {
                ForEach(sources) { slice in
                    Button { library.openOverviewScope(.source(slice.origin)) } label: {
                        HStack(spacing:7) {
                            Circle().fill(slice.color).frame(width:9,height:9)
                            Text(slice.name).lineLimit(1)
                            Spacer(minLength:0)
                            Text(slice.count,format:.number).fontWeight(.semibold).fixedSize()
                            Text(Double(slice.count) / Double(max(total,1)),format:.percent.precision(.fractionLength(1)))
                                .font(.callout).foregroundStyle(Color.secondary)
                                .frame(width:49,alignment:.trailing)
                        }
                        .monospacedDigit()
                        .frame(height:40).contentShape(Rectangle())
                    }
                    .buttonStyle(OverviewRowStyle())
                    .help(slice.name)
                }
            }
        }
    }
}

private struct OverviewShortcut: View {
    let library: Library
    let scope: Scope
    var body: some View {
        Button {library.openOverviewScope(scope)} label: {
            HStack(spacing:7) {
                LayeredIcon(name:library.sidebarIcon(for:scope),size:26)
                Text(library.displayName(for:scope)).lineLimit(1)
                Spacer(minLength:0)
                if scope == .promptShelf && library.shelf.loadFailed {
                    Image(systemName:"exclamationmark.triangle").foregroundStyle(.orange)
                        .accessibilityLabel("无法读取提示词")
                } else {
                    Text(library.count(in:scope),format:.number)
                        .font(.system(size:19,weight:.semibold,design:.rounded)).fixedSize()
                }
                Image(systemName:"chevron.right").font(.caption.weight(.semibold))
                    .foregroundStyle(Color.secondary)
            }
            .frame(maxWidth:.infinity,minHeight:34)
        }
        .buttonStyle(DetailCardButton())
        .help(library.displayName(for:scope))
    }
}

private struct RecentAdditions: View {
    let library: Library
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            Text("最近新增").font(.system(size:15,weight:.semibold))
                .accessibilityAddTraits(.isHeader).padding(.bottom,9)
            if library.recentSkills.isEmpty {
                Text("暂无新增技能").foregroundStyle(Color.secondary).padding(.vertical,16)
            }
            ForEach(library.recentSkills) { row in
                Button {library.show(row)} label: {
                    HStack(spacing:12) {
                        SkillIcon(skill:row,size:35)
                        VStack(alignment:.leading,spacing:4) {
                            Text(row.guide.title).font(.body.weight(.medium))
                            Text(verbatim:library.skillLocation(row))
                                .font(.callout).foregroundStyle(Color.secondary)
                        }
                        .lineLimit(1).multilineTextAlignment(.leading)
                        Spacer(minLength:0)
                        if let date = row.addedAt {
                            Text(date,format:.dateTime.month().day())
                                .font(.callout.monospacedDigit()).foregroundStyle(Color.secondary)
                                .fixedSize().help(date.formatted(date:.long,time:.shortened))
                        }
                        Image(systemName:"chevron.right").font(.caption.weight(.semibold))
                            .foregroundStyle(Color.secondary)
                    }
                    .frame(minHeight:61).contentShape(Rectangle())
                }
                .buttonStyle(OverviewRowStyle())
                .help(row.guide.title)
                .overlay(alignment:.bottom) {
                    if row.id != library.recentSkills.last?.id {
                        Divider().padding(.leading,47).opacity(0.6)
                    }
                }
            }
        }
    }
}

private struct OverviewRowStyle: ButtonStyle {
    @State private var hovered = false
    func makeBody(configuration:Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius:10)
                    .fill(Color.libraryBlack.opacity(configuration.isPressed ? 0.08 : hovered ? 0.04 : 0))
                    .padding(.horizontal,-7)
            }
            .onHover { hovered = $0 }
    }
}

